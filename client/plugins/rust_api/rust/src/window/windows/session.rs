//! Windows may end the process as soon as `WM_ENDSESSION` returns, so the
//! window procedure keeps the thread's messages, and with them the engine and
//! Dart, running until Dart reports the preferences written.

use std::ptr::{null, null_mut};
use std::time::{Duration, Instant};
use windows_sys::Win32::UI::WindowsAndMessaging::{
    DispatchMessageW, MsgWaitForMultipleObjectsEx, PeekMessageW, PostQuitMessage, TranslateMessage,
    ENDSESSION_CLOSEAPP, MSG, MWMO_INPUTAVAILABLE, PM_REMOVE, QS_ALLINPUT, WM_QUIT,
};

/// Well inside the time Windows waits before it lists the app as holding up
/// the shutdown.
pub(super) const BUDGET: Duration = Duration::from_secs(2);

/// An installer has Windows close the app whose files it replaces, and waits
/// for the process to end. The session goes on.
pub(super) fn closes_the_app_alone(lparam: isize) -> bool {
    lparam as u32 & ENDSESSION_CLOSEAPP != 0
}

pub(super) fn wait_while_pumping(
    budget: Duration,
    mut done: impl FnMut() -> bool,
    mut pump: impl FnMut(Duration) -> bool,
) -> bool {
    let deadline = Instant::now() + budget;
    loop {
        if done() {
            return true;
        }
        let left = deadline.saturating_duration_since(Instant::now());
        if left.is_zero() || !pump(left) {
            return done();
        }
    }
}

/// False once `WM_QUIT` arrives, which goes back for the outer loop.
pub(super) fn pump_messages(timeout: Duration) -> bool {
    let millis = u32::try_from(timeout.as_millis()).unwrap_or(u32::MAX - 1);
    unsafe {
        MsgWaitForMultipleObjectsEx(0, null(), millis, QS_ALLINPUT, MWMO_INPUTAVAILABLE);
        let mut message: MSG = std::mem::zeroed();
        while PeekMessageW(&mut message, null_mut(), 0, 0, PM_REMOVE) != 0 {
            if message.message == WM_QUIT {
                PostQuitMessage(message.wParam as i32);
                return false;
            }
            TranslateMessage(&message);
            DispatchMessageW(&message);
        }
    }
    true
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::cell::Cell;
    use windows_sys::Win32::UI::WindowsAndMessaging::ENDSESSION_LOGOFF;

    #[test]
    fn only_an_installer_closes_the_app_alone() {
        assert!(closes_the_app_alone(ENDSESSION_CLOSEAPP as isize));
        assert!(!closes_the_app_alone(0));
        // A log off sets the top bit, which a 32-bit value extends.
        assert!(!closes_the_app_alone(ENDSESSION_LOGOFF as i32 as isize));
    }

    #[test]
    fn a_save_already_reported_returns_without_pumping() {
        let pumps = Cell::new(0);

        let saved = wait_while_pumping(
            BUDGET,
            || true,
            |_| {
                pumps.set(pumps.get() + 1);
                true
            },
        );

        assert!(saved);
        assert_eq!(pumps.get(), 0);
    }

    #[test]
    fn pumping_stops_once_the_save_is_reported() {
        let pumps = Cell::new(0);

        let saved = wait_while_pumping(
            BUDGET,
            || pumps.get() == 3,
            |_| {
                pumps.set(pumps.get() + 1);
                true
            },
        );

        assert!(saved);
        assert_eq!(pumps.get(), 3);
    }

    #[test]
    fn a_save_never_reported_gives_up_after_the_budget() {
        let budget = Duration::from_millis(40);
        let longest = Cell::new(Duration::ZERO);
        let started = Instant::now();

        let saved = wait_while_pumping(
            budget,
            || false,
            |left| {
                longest.set(longest.get().max(left));
                std::thread::sleep(left.min(Duration::from_millis(5)));
                true
            },
        );

        assert!(!saved);
        assert!(started.elapsed() >= budget);
        assert!(longest.get() <= budget);
    }

    #[test]
    fn a_quit_message_ends_the_wait() {
        let pumps = Cell::new(0);

        let saved = wait_while_pumping(
            BUDGET,
            || false,
            |_| {
                pumps.set(pumps.get() + 1);
                false
            },
        );

        assert!(!saved);
        assert_eq!(pumps.get(), 1);
    }
}
