use super::outbox::Outbox;
use super::{access, frame, Event, EventSink};
#[cfg(unix)]
use interprocess::local_socket::tokio::{prelude::*, Listener};
#[cfg(unix)]
use interprocess::local_socket::{GenericFilePath, ListenerOptions};
use std::io;
use std::sync::{mpsc, Arc, Mutex, MutexGuard, PoisonError};
use std::thread::{self, JoinHandle};
#[cfg(unix)]
use std::time::Duration;
use tokio::io::{AsyncRead, AsyncWrite, AsyncWriteExt, BufReader};
#[cfg(windows)]
use tokio::net::windows::named_pipe::{NamedPipeServer, PipeMode, ServerOptions};
use tokio::sync::oneshot;
#[cfg(windows)]
use windows_sys::Win32::Foundation::ERROR_PIPE_NOT_CONNECTED;

#[cfg(unix)]
const STALE_SOCKET_RETRY_LIMIT: Duration = Duration::from_secs(1);

struct Control {
    events: Option<oneshot::Sender<EventSink>>,
    shutdown: Option<oneshot::Sender<()>>,
    worker: Option<JoinHandle<()>>,
}

/// A local socket serving one peer at a time from a thread of its own.
/// Dropping it ends that thread without waiting for it; `close` waits.
pub struct Server {
    outbox: Arc<Outbox>,
    control: Mutex<Control>,
}

impl Server {
    /// Returns once `address` is bound. Peers that connect before `events`
    /// attaches a sink wait in the backlog.
    pub fn bind(address: String) -> io::Result<Self> {
        let outbox = Arc::new(Outbox::default());
        let (bound_tx, bound_rx) = mpsc::sync_channel(1);
        let (events_tx, events_rx) = oneshot::channel();
        let (shutdown_tx, shutdown_rx) = oneshot::channel();
        let worker_outbox = Arc::clone(&outbox);
        let worker = thread::Builder::new()
            .name("ipc-server".into())
            .spawn(move || run(address, bound_tx, events_rx, shutdown_rx, worker_outbox))?;
        bound_rx
            .recv()
            .map_err(|_| io::Error::other("IPC server thread ended before binding"))??;
        Ok(Self {
            outbox,
            control: Mutex::new(Control {
                events: Some(events_tx),
                shutdown: Some(shutdown_tx),
                worker: Some(worker),
            }),
        })
    }

    pub fn events(&self, sink: EventSink) {
        if let Some(events) = self.control().events.take() {
            let _ = events.send(sink);
        }
    }

    pub fn send(&self, payload: &[u8]) -> io::Result<()> {
        self.outbox.push(frame::encode(payload)?)
    }

    pub fn close(&self) {
        let worker = {
            let mut control = self.control();
            control.events = None;
            control.shutdown = None;
            control.worker.take()
        };
        if let Some(worker) = worker {
            let _ = worker.join();
        }
    }

    fn control(&self) -> MutexGuard<'_, Control> {
        self.control.lock().unwrap_or_else(PoisonError::into_inner)
    }
}

fn run(
    address: String,
    bound: mpsc::SyncSender<io::Result<()>>,
    events: oneshot::Receiver<EventSink>,
    shutdown: oneshot::Receiver<()>,
    outbox: Arc<Outbox>,
) {
    let runtime = match tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()
    {
        Ok(runtime) => runtime,
        Err(error) => {
            let _ = bound.send(Err(error));
            return;
        }
    };
    runtime.block_on(async {
        let mut listener = match listen(&address) {
            Ok(listener) => listener,
            Err(error) => {
                let _ = bound.send(Err(error));
                return;
            }
        };
        let _ = bound.send(Ok(()));
        let serve = async {
            if let Ok(emit) = events.await {
                accept_peers(&mut listener, &emit, &outbox).await;
            }
        };
        tokio::select! {
            _ = serve => {}
            _ = shutdown => {}
        }
        outbox.close();
    });
}

#[cfg(unix)]
fn listen(address: &str) -> io::Result<Listener> {
    let options = ListenerOptions::new()
        .name(address.to_fs_name::<GenericFilePath>()?)
        .try_overwrite(true)
        .max_spin_time(STALE_SOCKET_RETRY_LIMIT);
    let listener = access::owner_only(options).create_tokio()?;
    access::restrict_socket(address)?;
    Ok(listener)
}

#[cfg(unix)]
async fn accept_peers(listener: &Listener, emit: &EventSink, outbox: &Outbox) {
    loop {
        let stream = match listener.accept().await {
            Ok(stream) => stream,
            Err(error) => {
                emit(Event::Failed(format!("accept error: {error}")));
                return;
            }
        };
        let pid = match access::admit(&stream) {
            Ok(pid) => pid,
            Err(error) => {
                if cfg!(debug_assertions) {
                    eprintln!("[IPC] rejected connection: {error}");
                }
                continue;
            }
        };
        let (reader, writer) = stream.split();
        if !serve_peer(pid, reader, writer, emit, outbox).await {
            return;
        }
    }
}

/// The Core trusts whoever created the pipe, so this holds the only instance
/// the name may have, leaving no other process room to add one.
#[cfg(windows)]
fn listen(address: &str) -> io::Result<NamedPipeServer> {
    ServerOptions::new()
        .first_pipe_instance(true)
        .max_instances(1)
        .reject_remote_clients(true)
        .pipe_mode(PipeMode::Byte)
        .create(address)
}

#[cfg(windows)]
async fn accept_peers(pipe: &mut NamedPipeServer, emit: &EventSink, outbox: &Outbox) {
    let mut accepted = pipe.connect().await;
    loop {
        if let Err(error) = accepted {
            emit(Event::Failed(format!("accept error: {error}")));
            return;
        }
        match access::admit(pipe) {
            Ok(pid) => {
                let (reader, writer) = tokio::io::split(&mut *pipe);
                if !serve_peer(pid, reader, writer, emit, outbox).await {
                    return;
                }
            }
            Err(error) if cfg!(debug_assertions) => {
                eprintln!("[IPC] rejected connection: {error}");
            }
            Err(_) => {}
        }
        accepted = reconnect(pipe).await;
    }
}

/// Waits for the next client on the same instance, as closing it would free the
/// name for a moment. mio carries the last client's unread data, and the errors
/// of reads and writes the disconnect cut short, over to the next client, so both
/// are drained here: reads until one fails with `ERROR_PIPE_NOT_CONNECTED`, the
/// error mio then keeps being taken once the next client is in.
#[cfg(windows)]
async fn reconnect(pipe: &NamedPipeServer) -> io::Result<()> {
    pipe.disconnect()?;
    let mut scratch = [0; 4096];
    loop {
        pipe.readable().await?;
        if matches!(pipe.try_read(&mut scratch), Err(error)
            if error.raw_os_error() == Some(ERROR_PIPE_NOT_CONNECTED as i32))
        {
            break;
        }
    }
    loop {
        pipe.writable().await?;
        if !matches!(pipe.try_write(&[]), Err(error) if error.kind() == io::ErrorKind::WouldBlock) {
            break;
        }
    }
    pipe.connect().await?;
    pipe.readable().await?;
    let _ = pipe.try_read(&mut scratch);
    Ok(())
}

async fn serve_peer(
    pid: Option<u32>,
    reader: impl AsyncRead + Unpin,
    writer: impl AsyncWrite + Unpin,
    emit: &EventSink,
    outbox: &Outbox,
) -> bool {
    // The host may send as soon as it sees `Connected`.
    outbox.open();
    let listening = emit(Event::Connected { pid });
    let error = if listening {
        exchange(reader, writer, emit, outbox).await
    } else {
        None
    };
    outbox.close();
    listening && emit(Event::Disconnected { error })
}

async fn exchange(
    reader: impl AsyncRead + Unpin,
    writer: impl AsyncWrite + Unpin,
    emit: &EventSink,
    outbox: &Outbox,
) -> Option<String> {
    let result = tokio::select! {
        result = receive(reader, emit) => result,
        result = transmit(writer, outbox) => result,
    };
    match result {
        Err(error) if !is_peer_gone(&error) => Some(error.to_string()),
        _ => None,
    }
}

async fn receive(reader: impl AsyncRead + Unpin, emit: &EventSink) -> io::Result<()> {
    let mut reader = BufReader::new(reader);
    loop {
        let payload = frame::read(&mut reader).await?;
        if !emit(Event::Message(payload)) {
            return Ok(());
        }
    }
}

async fn transmit(mut writer: impl AsyncWrite + Unpin, outbox: &Outbox) -> io::Result<()> {
    loop {
        let frame = outbox.next().await;
        writer.write_all(&frame).await?;
    }
}

fn is_peer_gone(error: &io::Error) -> bool {
    matches!(
        error.kind(),
        io::ErrorKind::UnexpectedEof | io::ErrorKind::ConnectionReset | io::ErrorKind::BrokenPipe
    )
}

#[cfg(all(test, unix))]
mod tests {
    use super::*;
    use std::io::{Read, Write};
    use std::os::unix::fs::PermissionsExt;
    use std::os::unix::net::{UnixListener, UnixStream};
    use std::path::Path;
    use std::sync::atomic::{AtomicUsize, Ordering};
    use std::sync::mpsc::{channel, Receiver};
    use std::time::Instant;

    const WAIT: Duration = Duration::from_secs(5);

    fn socket_path() -> String {
        static NEXT: AtomicUsize = AtomicUsize::new(0);
        let name = format!(
            "flclash-ipc-{}-{}.sock",
            std::process::id(),
            NEXT.fetch_add(1, Ordering::Relaxed),
        );
        std::env::temp_dir().join(name).to_str().unwrap().to_owned()
    }

    fn attach(server: &Server) -> Receiver<Event> {
        let (tx, rx) = channel();
        server.events(Box::new(move |event| tx.send(event).is_ok()));
        rx
    }

    fn serve(path: &str) -> (Server, Receiver<Event>) {
        let server = Server::bind(path.to_owned()).unwrap();
        let events = attach(&server);
        (server, events)
    }

    fn connect(path: &str) -> UnixStream {
        let peer = UnixStream::connect(path).unwrap();
        peer.set_read_timeout(Some(WAIT)).unwrap();
        peer
    }

    fn next(events: &Receiver<Event>) -> Event {
        events.recv_timeout(WAIT).expect("no IPC event arrived")
    }

    fn expect_connected(events: &Receiver<Event>) {
        assert!(matches!(next(events), Event::Connected { .. }));
    }

    fn write_frame(peer: &mut UnixStream, payload: &[u8]) {
        peer.write_all(&frame::encode(payload).unwrap()).unwrap();
    }

    fn read_frame(peer: &mut UnixStream) -> Vec<u8> {
        let mut header = [0; 4];
        peer.read_exact(&mut header).unwrap();
        let mut payload = vec![0; u32::from_le_bytes(header) as usize];
        peer.read_exact(&mut payload).unwrap();
        payload
    }

    fn wait_until(condition: impl Fn() -> bool) {
        let deadline = Instant::now() + WAIT;
        while !condition() {
            assert!(Instant::now() < deadline, "condition never held");
            thread::sleep(Duration::from_millis(5));
        }
    }

    #[test]
    fn frames_flow_both_ways_between_connect_and_disconnect() {
        let path = socket_path();
        let (server, events) = serve(&path);
        let mut peer = connect(&path);
        expect_connected(&events);

        write_frame(&mut peer, b"ping");
        assert_eq!(next(&events), Event::Message(b"ping".to_vec()));

        server.send(b"pong").unwrap();
        assert_eq!(read_frame(&mut peer), b"pong");

        drop(peer);
        assert_eq!(next(&events), Event::Disconnected { error: None });
        server.close();
    }

    #[cfg(target_os = "linux")]
    #[test]
    fn a_connection_reports_the_peer_process() {
        let path = socket_path();
        let (server, events) = serve(&path);
        let _peer = connect(&path);

        let pid = Some(std::process::id());
        assert_eq!(next(&events), Event::Connected { pid });
        server.close();
    }

    #[test]
    fn frames_sent_in_a_burst_arrive_in_order() {
        let path = socket_path();
        let (server, events) = serve(&path);
        let mut peer = connect(&path);
        expect_connected(&events);

        for index in 0..200_u32 {
            server.send(&index.to_le_bytes()).unwrap();
            write_frame(&mut peer, &index.to_le_bytes());
        }

        for index in 0..200_u32 {
            assert_eq!(read_frame(&mut peer), index.to_le_bytes());
            assert_eq!(next(&events), Event::Message(index.to_le_bytes().to_vec()));
        }
        server.close();
    }

    #[test]
    fn a_frame_larger_than_the_socket_buffer_arrives_whole() {
        let path = socket_path();
        let (server, events) = serve(&path);
        let mut peer = connect(&path);
        expect_connected(&events);
        let payload: Vec<u8> = (0..4 * 1024 * 1024).map(|index| index as u8).collect();

        server.send(&payload).unwrap();
        assert_eq!(read_frame(&mut peer), payload);

        write_frame(&mut peer, &payload);
        assert_eq!(next(&events), Event::Message(payload));
        server.close();
    }

    #[test]
    fn the_next_peer_is_served_after_the_last_one_left() {
        let path = socket_path();
        let (server, events) = serve(&path);
        drop(connect(&path));
        expect_connected(&events);
        assert_eq!(next(&events), Event::Disconnected { error: None });

        let mut peer = connect(&path);
        expect_connected(&events);
        server.send(b"again").unwrap();

        assert_eq!(read_frame(&mut peer), b"again");
        server.close();
    }

    #[test]
    fn a_send_without_a_peer_is_refused() {
        let path = socket_path();
        let (server, events) = serve(&path);
        assert_eq!(
            server.send(b"early").unwrap_err().kind(),
            io::ErrorKind::NotConnected,
        );

        drop(connect(&path));
        expect_connected(&events);
        assert_eq!(next(&events), Event::Disconnected { error: None });

        assert_eq!(
            server.send(b"late").unwrap_err().kind(),
            io::ErrorKind::NotConnected,
        );
        server.close();
    }

    #[test]
    fn a_peer_that_connects_before_events_are_attached_is_still_reported() {
        let path = socket_path();
        let server = Server::bind(path.clone()).unwrap();
        let mut peer = connect(&path);
        write_frame(&mut peer, b"early");

        let events = attach(&server);

        expect_connected(&events);
        assert_eq!(next(&events), Event::Message(b"early".to_vec()));
        server.close();
    }

    #[test]
    fn an_oversized_frame_ends_the_connection_with_an_error() {
        let path = socket_path();
        let (server, events) = serve(&path);
        let mut peer = connect(&path);
        expect_connected(&events);

        let header = (frame::MAX_FRAME_SIZE as u32 + 1).to_le_bytes();
        peer.write_all(&header).unwrap();

        let Event::Disconnected { error: Some(error) } = next(&events) else {
            panic!("the connection did not end with an error");
        };
        assert!(error.contains("exceeds"), "{error}");
        assert_eq!(peer.read(&mut [0; 1]).unwrap(), 0);
        server.close();
    }

    #[test]
    fn closing_disconnects_the_peer_and_removes_the_socket() {
        let path = socket_path();
        let (server, events) = serve(&path);
        let mut peer = connect(&path);
        expect_connected(&events);

        server.close();

        assert_eq!(peer.read(&mut [0; 1]).unwrap(), 0);
        assert!(!Path::new(&path).exists());
        assert!(events.recv_timeout(WAIT).is_err());
        assert_eq!(
            server.send(b"closed").unwrap_err().kind(),
            io::ErrorKind::NotConnected,
        );
        server.close();
    }

    #[test]
    fn dropping_the_server_releases_the_socket() {
        let path = socket_path();
        let (server, _events) = serve(&path);

        drop(server);

        wait_until(|| !Path::new(&path).exists());
    }

    #[test]
    fn the_server_ends_once_nobody_listens_for_events() {
        let path = socket_path();
        let (_server, events) = serve(&path);
        drop(events);

        let _peer = connect(&path);

        wait_until(|| !Path::new(&path).exists());
    }

    #[test]
    fn binding_takes_over_a_stale_socket_file() {
        let path = socket_path();
        drop(UnixListener::bind(&path).unwrap());
        assert!(Path::new(&path).exists());

        let (server, events) = serve(&path);
        let _peer = connect(&path);

        expect_connected(&events);
        server.close();
    }

    #[test]
    fn the_socket_is_reachable_by_its_owner_only() {
        let path = socket_path();
        let server = Server::bind(path.clone()).unwrap();

        let mode = std::fs::metadata(&path).unwrap().permissions().mode();

        assert_eq!(mode & 0o777, 0o600);
        server.close();
    }

    #[test]
    fn an_unusable_address_fails_the_bind() {
        let path = std::env::temp_dir()
            .join("flclash-ipc-missing-dir")
            .join("core.sock");

        assert!(Server::bind(path.to_str().unwrap().to_owned()).is_err());
    }
}

#[cfg(all(test, windows))]
mod windows_tests {
    use super::*;
    use std::sync::atomic::{AtomicUsize, Ordering};
    use std::sync::mpsc::{channel, Receiver};
    use std::time::{Duration, Instant};
    use tokio::io::AsyncReadExt;
    use tokio::net::windows::named_pipe::{ClientOptions, NamedPipeClient};
    use tokio::runtime::Runtime;
    use windows_sys::Win32::Foundation::ERROR_PIPE_BUSY;

    const WAIT: Duration = Duration::from_secs(5);

    fn pipe_name() -> String {
        static NEXT: AtomicUsize = AtomicUsize::new(0);
        format!(
            r"\\.\pipe\flclash-ipc-{}-{}",
            std::process::id(),
            NEXT.fetch_add(1, Ordering::Relaxed),
        )
    }

    fn runtime() -> Runtime {
        tokio::runtime::Builder::new_current_thread()
            .enable_all()
            .build()
            .unwrap()
    }

    fn attach(server: &Server) -> Receiver<Event> {
        let (tx, rx) = channel();
        server.events(Box::new(move |event| tx.send(event).is_ok()));
        rx
    }

    fn serve(name: &str) -> (Server, Receiver<Event>) {
        let server = Server::bind(name.to_owned()).unwrap();
        let events = attach(&server);
        (server, events)
    }

    fn next(events: &Receiver<Event>) -> Event {
        events.recv_timeout(WAIT).expect("no IPC event arrived")
    }

    fn expect_connected(events: &Receiver<Event>) {
        let pid = Some(std::process::id());
        assert_eq!(next(events), Event::Connected { pid });
    }

    fn create_instance(name: &str) -> io::Result<()> {
        let runtime = runtime();
        let _context = runtime.enter();
        ServerOptions::new().create(name).map(drop)
    }

    /// Fields drop in order: the pipe's cancelled read holds its handle open
    /// until the runtime dropped after it completes that read.
    struct Peer {
        pipe: NamedPipeClient,
        runtime: Runtime,
    }

    impl Peer {
        fn connect(name: &str) -> Self {
            let runtime = runtime();
            let deadline = Instant::now() + WAIT;
            let pipe = loop {
                let opened = {
                    let _context = runtime.enter();
                    ClientOptions::new().open(name)
                };
                match opened {
                    Err(error)
                        if error.raw_os_error() == Some(ERROR_PIPE_BUSY as i32)
                            && Instant::now() < deadline =>
                    {
                        thread::sleep(Duration::from_millis(5));
                    }
                    opened => break opened.unwrap(),
                }
            };
            Self { pipe, runtime }
        }

        fn write(&mut self, bytes: &[u8]) {
            let Self { pipe, runtime } = self;
            runtime.block_on(pipe.write_all(bytes)).unwrap();
        }

        fn write_frame(&mut self, payload: &[u8]) {
            self.write(&frame::encode(payload).unwrap());
        }

        fn read(&mut self, buf: &mut [u8]) -> io::Result<usize> {
            let Self { pipe, runtime } = self;
            runtime
                .block_on(async { tokio::time::timeout(WAIT, pipe.read(buf)).await })
                .expect("the peer's read never ended")
        }

        fn read_frame(&mut self) -> Vec<u8> {
            let Self { pipe, runtime } = self;
            runtime
                .block_on(async { tokio::time::timeout(WAIT, frame::read(pipe)).await })
                .expect("no frame arrived")
                .unwrap()
        }
    }

    #[test]
    fn the_pipe_never_gets_a_second_instance() {
        let name = pipe_name();
        let (server, events) = serve(&name);
        let assert_refused = || {
            let error = create_instance(&name).unwrap_err();
            assert_eq!(error.raw_os_error(), Some(ERROR_PIPE_BUSY as i32));
        };
        assert_refused();

        let peer = Peer::connect(&name);
        expect_connected(&events);
        assert_refused();

        drop(peer);
        assert_eq!(next(&events), Event::Disconnected { error: None });
        assert_refused();
        server.close();
    }

    #[test]
    fn the_next_peer_is_served_after_the_last_one_left() {
        let name = pipe_name();
        let (server, events) = serve(&name);

        for round in 0..3 {
            let mut peer = Peer::connect(&name);
            expect_connected(&events);

            let ping = format!("ping {round}");
            peer.write_frame(ping.as_bytes());
            assert_eq!(next(&events), Event::Message(ping.into_bytes()));

            let pong = format!("pong {round}");
            server.send(pong.as_bytes()).unwrap();
            assert_eq!(peer.read_frame(), pong.as_bytes());

            drop(peer);
            assert_eq!(next(&events), Event::Disconnected { error: None });
        }
        server.close();
    }

    #[test]
    fn a_peer_that_connects_before_events_are_attached_is_still_reported() {
        let name = pipe_name();
        let server = Server::bind(name.clone()).unwrap();
        let mut peer = Peer::connect(&name);
        peer.write_frame(b"early");

        let events = attach(&server);

        expect_connected(&events);
        assert_eq!(next(&events), Event::Message(b"early".to_vec()));
        server.close();
    }

    #[test]
    fn nothing_an_abandoned_peer_left_behind_reaches_the_next_one() {
        let name = pipe_name();
        let (server, events) = serve(&name);
        let mut abandoned = Peer::connect(&name);
        expect_connected(&events);
        server.send(&vec![0; 1024 * 1024]).unwrap();
        assert_ne!(abandoned.read(&mut [0; 4]).unwrap(), 0);
        let mut oversized = (frame::MAX_FRAME_SIZE as u32 + 1).to_le_bytes().to_vec();
        oversized.resize(64 * 1024, 0xEE);

        abandoned.write(&oversized);

        let Event::Disconnected { error: Some(error) } = next(&events) else {
            panic!("the connection did not end with an error");
        };
        assert!(error.contains("exceeds"), "{error}");

        let mut successor = Peer::connect(&name);
        expect_connected(&events);
        successor.write_frame(b"fresh");
        assert_eq!(next(&events), Event::Message(b"fresh".to_vec()));
        server.send(b"clean").unwrap();
        assert_eq!(successor.read_frame(), b"clean");
        server.close();
    }

    #[test]
    fn closing_disconnects_the_peer_and_frees_the_name() {
        let name = pipe_name();
        let (server, events) = serve(&name);
        let mut peer = Peer::connect(&name);
        expect_connected(&events);

        server.close();

        assert_eq!(peer.read(&mut [0; 1]).unwrap(), 0);
        assert!(events.recv_timeout(WAIT).is_err());
        assert_eq!(
            server.send(b"closed").unwrap_err().kind(),
            io::ErrorKind::NotConnected,
        );
        Server::bind(name).unwrap().close();
    }

    #[test]
    fn binding_a_name_another_server_holds_fails() {
        let name = pipe_name();
        let runtime = runtime();
        let _context = runtime.enter();
        let _squatter = ServerOptions::new().create(&name).unwrap();

        let error = Server::bind(name).err().expect("bound a name already held");

        assert_eq!(error.kind(), io::ErrorKind::PermissionDenied);
    }
}
