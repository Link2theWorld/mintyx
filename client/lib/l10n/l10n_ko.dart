// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'l10n.dart';

// ignore_for_file: type=lint

/// The translations for Korean (`ko`).
class AppLocalizationsKo extends AppLocalizations {
  AppLocalizationsKo([String locale = 'ko']) : super(locale);

  @override
  String get rule => '규칙';

  @override
  String get rules => '규칙';

  @override
  String get global => '전역';

  @override
  String get direct => '직접';

  @override
  String get dashboard => '홈';

  @override
  String get proxies => '프록시';

  @override
  String get profile => '프로필';

  @override
  String get profiles => '서버';

  @override
  String get tools => '설정';

  @override
  String get logs => '로그';

  @override
  String get resources => '리소스';

  @override
  String get trafficUsage => '트래픽 사용량';

  @override
  String get networkSpeed => '네트워크 속도';

  @override
  String get outboundMode => '아웃바운드 모드';

  @override
  String get serviceStatus => '서비스 상태';

  @override
  String get serviceRestricted => '접근 제한됨';

  @override
  String get serviceAvailable => '사용 가능';

  @override
  String get serviceUnavailable => '사용 불가';

  @override
  String get serviceFailed => '확인 실패';

  @override
  String get serviceDisallowedIsp => '허용되지 않는 ISP';

  @override
  String get serviceBlocked => '차단됨';

  @override
  String get serviceUnsupportedRegion => '지원하지 않는 지역';

  @override
  String get serviceOriginalsOnly => '오리지널 콘텐츠만';

  @override
  String get serviceComingSoon => '출시 예정';

  @override
  String get servicePending => '확인 전';

  @override
  String get serviceManage => '서비스 관리';

  @override
  String get serviceCheckAll => '모두 확인';

  @override
  String get upload => '업로드';

  @override
  String get download => '다운로드';

  @override
  String get usedTraffic => '사용한 트래픽';

  @override
  String get totalTraffic => '전체 트래픽';

  @override
  String get expireTime => '만료 시간';

  @override
  String get settings => '설정';

  @override
  String get language => '언어';

  @override
  String get defaultText => '기본값';

  @override
  String get more => '더 보기';

  @override
  String get other => '기타';

  @override
  String get about => '정보';

  @override
  String get en => '영어';

  @override
  String get es => '스페인어';

  @override
  String get fr => '프랑스어';

  @override
  String get ja => '일본어';

  @override
  String get ko => '한국어';

  @override
  String get ru => '러시아어';

  @override
  String get zhCN => '중국어 간체';

  @override
  String get theme => '테마';

  @override
  String get extend => '확장';

  @override
  String get runtimeConfig => '런타임 구성';

  @override
  String get allowLan => 'LAN 허용';

  @override
  String get tun => 'TUN';

  @override
  String get tunDesc => 'TUN은 관리자 모드에서만 작동합니다.';

  @override
  String get minimizeOnExit => '종료 시 최소화';

  @override
  String get autoLaunch => '자동 실행';

  @override
  String get silentLaunch => '백그라운드 실행';

  @override
  String get autoRun => '자동 시작';

  @override
  String get autoRunDesc => '자동 시작은 앱을 열 때 프록시를 시작합니다.';

  @override
  String get logcat => 'Logcat';

  @override
  String get logcatDesc => 'Logcat을 끄면 로그 항목이 숨겨집니다.';

  @override
  String get updateChannel => '업데이트 채널';

  @override
  String get updateChannelStable => '정식 버전';

  @override
  String get updateChannelPre => '프리릴리스';

  @override
  String get checkCertificate => 'TLS 인증서 검증';

  @override
  String get checkCertificateDesc => 'TLS 검증을 끄면 구독과 백업이 중간자 공격에 노출됩니다.';

  @override
  String get accessControl => '접근 제어';

  @override
  String get edit => '편집';

  @override
  String get confirm => '확인';

  @override
  String get update => '업데이트';

  @override
  String get add => '추가';

  @override
  String get save => '저장';

  @override
  String get delete => '삭제';

  @override
  String get seconds => '초';

  @override
  String get qrcode => 'QR 코드';

  @override
  String get qrcodeDesc => 'QR 코드를 스캔하여 프로필 가져오기';

  @override
  String get url => 'URL';

  @override
  String get link => '링크';

  @override
  String get file => '파일';

  @override
  String get name => '이름';

  @override
  String get profileNameNullValidationDesc => '프로필 이름을 입력하세요';

  @override
  String get rename => '이름 변경';

  @override
  String get profileUrlNullValidationDesc => '프로필 URL을 입력하세요';

  @override
  String get profileUrlInvalidValidationDesc => '올바른 프로필 URL을 입력하세요';

  @override
  String get autoUpdate => '자동 업데이트';

  @override
  String get autoUpdateInterval => '자동 업데이트 간격';

  @override
  String get profileAutoUpdateIntervalNullValidationDesc => '자동 업데이트 간격을 입력하세요';

  @override
  String get profileAutoUpdateIntervalInvalidValidationDesc => '올바른 간격을 입력하세요';

  @override
  String get themeMode => '테마 모드';

  @override
  String get themeColor => '테마 색상';

  @override
  String get preview => '미리보기';

  @override
  String get auto => '자동';

  @override
  String get light => '라이트';

  @override
  String get dark => '다크';

  @override
  String get importFromLink => '링크에서 가져오기';

  @override
  String get sendFromPhone => '휴대폰에서 보내기';

  @override
  String get sendFromPhoneTip =>
      '휴대폰 카메라로 코드를 스캔한 뒤 열린 페이지에 링크를 붙여 넣으세요. 두 기기가 같은 네트워크에 연결되어 있어야 합니다.';

  @override
  String get sendFromPhoneNoNetwork => '이 기기는 로컬 네트워크에 연결되어 있지 않습니다';

  @override
  String get sendFromPhonePermissionDenied =>
      '휴대폰에서 링크를 받으려면 Myntra가 로컬 네트워크에 접근할 수 있도록 \'근처 기기\' 권한이 필요합니다. 앱 설정에서 켜 주세요.';

  @override
  String get sendFromPhonePageTitle => 'Myntra로 링크 보내기';

  @override
  String get sendFromPhonePageHint => '구독 링크 또는 프록시 공유 링크';

  @override
  String get send => '보내기';

  @override
  String get sendFromPhonePageSent => '보냈습니다. 다른 기기에서 가져오기를 확인하세요.';

  @override
  String get sendFromPhoneConfirmTitle => '휴대폰에서 받은 링크를 가져올까요?';

  @override
  String get shareQrcodeTip => '다른 기기의 Myntra로 스캔하면 같은 서버를 추가할 수 있습니다.';

  @override
  String get qrcodeTooLongTip => '이 링크는 너무 길어 QR 코드로 만들 수 없습니다. 링크 복사를 사용하세요.';

  @override
  String get submit => '제출';

  @override
  String createProfileFromUrlTip(Object url) {
    return '$url을(를) 내 서버에 추가할까요?';
  }

  @override
  String get create => '만들기';

  @override
  String get pleaseUploadValidQrcode => '올바른 QR 코드를 업로드하세요';

  @override
  String get blacklistMode => '블랙리스트 모드';

  @override
  String get whitelistMode => '화이트리스트 모드';

  @override
  String get selectAll => '모두 선택';

  @override
  String get cancelSelectAll => '모두 선택 해제';

  @override
  String get appAccessControl => '앱 접근 제어';

  @override
  String get accessControlAllowDesc => '선택한 앱만 VPN을 거칩니다';

  @override
  String get accessControlNotAllowDesc => '선택한 앱은 VPN에서 제외됩니다';

  @override
  String get accessControlDisabledDesc => '앱 접근 제어가 꺼져 있습니다';

  @override
  String accessControlSelectedCount(num count) {
    return '$count개 선택됨';
  }

  @override
  String get port => '포트';

  @override
  String get logLevel => '로그 수준';

  @override
  String get show => '표시';

  @override
  String get exit => '종료';

  @override
  String get systemProxy => '시스템 프록시';

  @override
  String get safeMode => '안전 모드';

  @override
  String safeModeAppTitle(Object appName) {
    return '$appName (안전 모드)';
  }

  @override
  String get project => '프로젝트';

  @override
  String get core => '코어';

  @override
  String get tabAnimation => '탭 애니메이션';

  @override
  String desc(Object core) {
    return '$core 기반의 멀티 플랫폼 프록시 클라이언트로, 간편하게 사용할 수 있으며 오픈 소스이고 광고가 없습니다.';
  }

  @override
  String get startVpn => 'VPN 시작 중…';

  @override
  String get stopVpn => 'VPN 중지 중…';

  @override
  String get localNetworkDeniedTip =>
      '로컬 네트워크 권한이 거부되었습니다. gvisor 스택을 사용하므로 LAN에 연결할 수 없습니다.';

  @override
  String get compatible => '호환 모드';

  @override
  String get notSelectedTip => '현재 프록시 그룹은 선택할 수 없습니다';

  @override
  String get changeProxyFailedTip => '프록시를 전환하지 못해 이전 선택을 복원했습니다';

  @override
  String get databaseWriteFailedTip => '변경 사항을 저장하지 못해 되돌렸습니다';

  @override
  String get tip => '안내';

  @override
  String get account => '계정';

  @override
  String get backup => '백업';

  @override
  String get backupSuccess => '백업 완료';

  @override
  String get noInfo => '정보 없음';

  @override
  String get pleaseBindWebDAV => 'WebDAV를 연결하세요';

  @override
  String get bind => '연결';

  @override
  String get connectivity => '연결 상태: ';

  @override
  String get webDAVConfiguration => 'WebDAV 구성';

  @override
  String get address => '주소';

  @override
  String get addressTip => '올바른 WebDAV 주소를 입력하세요';

  @override
  String get password => '비밀번호';

  @override
  String get authentication => '인증';

  @override
  String get authenticationSystemProxyDesc =>
      '인증이 켜져 있는 동안에는 시스템 프록시가 적용되지 않습니다.';

  @override
  String get checkUpdate => '업데이트 확인';

  @override
  String get discoverNewVersion => '새 버전 발견';

  @override
  String get checkUpdateError => '이미 최신 버전입니다';

  @override
  String get goDownload => '다운로드';

  @override
  String get unknown => '알 수 없음';

  @override
  String get country => '지역';

  @override
  String get search => '검색';

  @override
  String get externalController => '외부 컨트롤러';

  @override
  String get externalControllerDesc => '외부 컨트롤러는 9090 포트에서 수신합니다.';

  @override
  String get externalControllerSecret => '외부 컨트롤러 시크릿';

  @override
  String get ipv6Desc => 'IPv6 트래픽은 IPv6가 켜져 있을 때만 수신됩니다.';

  @override
  String get app => '앱';

  @override
  String get general => '일반';

  @override
  String get startupAndBackground => '시작 및 백그라운드';

  @override
  String get logsAndDiagnostics => '로그 및 진단';

  @override
  String get userAgent => 'User-Agent';

  @override
  String get unifiedDelay => '통합 지연';

  @override
  String get tcpConcurrent => 'TCP 동시 연결';

  @override
  String get geodataLoader => 'Geo 저메모리 모드';

  @override
  String get requests => '요청';

  @override
  String get recentRequests => '최근 요청';

  @override
  String get alwaysFindProcess => '항상 프로세스 찾기';

  @override
  String get init => '초기화';

  @override
  String get infiniteTime => '만료되지 않음';

  @override
  String get connections => '연결';

  @override
  String get liveConnections => '실시간 연결';

  @override
  String get speed => '속도';

  @override
  String get closeActiveConnections => '활성 연결 모두 닫기';

  @override
  String closeActiveConnectionsTip(int count) {
    return '활성 연결 $count개를 모두 닫을까요? 사용 중인 앱은 스스로 다시 연결하지만 진행 중인 다운로드나 통화는 끊길 수 있습니다.';
  }

  @override
  String get connectionsAll => '전체';

  @override
  String get connectionsActive => '활성';

  @override
  String get connectionsFailed => '실패';

  @override
  String get connectionsDecrypted => '복호화됨';

  @override
  String get connectionRuleGlobal => '전역 모드';

  @override
  String get connectionRuleNone => '규칙 없음';

  @override
  String get failureRefused => '거부됨';

  @override
  String get failureUnreachable => '도달 불가';

  @override
  String get failureDns => 'DNS 확인 실패';

  @override
  String get dnsNoSuchDomain => '도메인이 존재하지 않음';

  @override
  String get dnsServerFailure => '업스트림 오류';

  @override
  String get dnsRefused => '업스트림이 거부함';

  @override
  String get dnsTimedOut => '쿼리 시간 초과';

  @override
  String get dnsBlockedByRule => '규칙으로 차단됨';

  @override
  String get failureHandshake => '핸드셰이크 실패';

  @override
  String get failureOther => '기타 오류';

  @override
  String get connectionClosed => '종료됨';

  @override
  String get timeline => '타임라인';

  @override
  String get connectionInfo => '정보';

  @override
  String get decryption => '복호화';

  @override
  String connectionRuleIndex(Object number) {
    return '$number번째';
  }

  @override
  String get handshake => '핸드셰이크';

  @override
  String get now => '지금';

  @override
  String get mitmCertificateRefused => '클라이언트가 인증서를 거부함';

  @override
  String get connectionEndLocal => '로컬에서 닫힘';

  @override
  String get connectionEndRemote => '원격에서 닫힘';

  @override
  String get connectionEndFinished => '종료됨';

  @override
  String get connectionEndReset => '재설정됨';

  @override
  String get connectionEndCore => '코어가 닫음';

  @override
  String get fakeIpMapping => 'fake-ip 매핑';

  @override
  String get dnsFromHosts => 'hosts에서';

  @override
  String get condition => '조건';

  @override
  String get addCondition => '조건 추가';

  @override
  String get conditionField => '필드';

  @override
  String get conditionContains => '포함';

  @override
  String get conditionEquals => '같음';

  @override
  String get conditionTip =>
      '같은 필드의 조건은 하나만 맞으면 되고, 다른 필드의 조건은 모두 맞아야 합니다. 검색창도 같은 형식을 씁니다. 예: host:github.com -app:chrome';

  @override
  String get conditionNotContains => '포함 안 함';

  @override
  String get conditionNotEquals => '같지 않음';

  @override
  String get editCondition => '조건 편집';

  @override
  String conditionValuesIn(String field) {
    return '현재 연결의 $field';
  }

  @override
  String conditionShows(String count) {
    return '연결 $count개로 좁혀집니다';
  }

  @override
  String get conditionRows => '같은 줄은 하나만, 모든 줄은 모두 충족';

  @override
  String get clearAll => '모두 지우기';

  @override
  String get conditionOr => '또는';

  @override
  String get selectConnection => '연결을 선택하세요';

  @override
  String get selectConnectionHint => '타임라인, HTTP 요청, 연결 정보가 여기에 표시됩니다';

  @override
  String get selectDnsQuery => '쿼리를 선택하세요';

  @override
  String get selectDnsQueryHint => '응답, 업스트림, 관련 연결이 여기에 표시됩니다';

  @override
  String get relatedConnections => '관련 연결';

  @override
  String get upstream => '업스트림';

  @override
  String get dnsQueryFields => '쿼리';

  @override
  String dnsQueryAskedBy(String initiator) {
    return '$initiator에서 요청';
  }

  @override
  String get dnsConditionTip => '같은 필드의 조건은 하나만 맞으면 되고, 다른 필드의 조건은 모두 맞아야 합니다.';

  @override
  String dnsConditionValuesIn(String field) {
    return '현재 쿼리의 $field';
  }

  @override
  String dnsConditionShows(String count) {
    return '쿼리 $count개로 좁혀집니다';
  }

  @override
  String get connectionPath => '경로';

  @override
  String get processPath => '프로세스 경로';

  @override
  String get proxyNode => '노드';

  @override
  String get closingTime => '종료 시간';

  @override
  String processUid(int uid) {
    return 'UID $uid';
  }

  @override
  String get onlyThisApp => '이 앱만 보기';

  @override
  String get onlyThisDomain => '이 도메인만 보기';

  @override
  String get hideThisHost => '이 호스트 숨기기';

  @override
  String get copySummary => '요약 복사';

  @override
  String get copyDomain => '도메인 복사';

  @override
  String get copyAnswers => '응답 복사';

  @override
  String get viewHttp => 'HTTP 보기';

  @override
  String get inbound => '인바운드';

  @override
  String get intranetIP => '내부망 IP';

  @override
  String get view => '보기';

  @override
  String get cut => '잘라내기';

  @override
  String get copy => '복사';

  @override
  String get clipboardWriteFailed => '클립보드에 복사하지 못했습니다. 선택 영역이 너무 클 수 있습니다';

  @override
  String get paste => '붙여넣기';

  @override
  String get testUrl => '테스트 URL';

  @override
  String get delayTestTimeout => '지연 테스트 시간 제한';

  @override
  String get sync => '동기화';

  @override
  String get exclude => '최근 작업에서 숨기기';

  @override
  String get compact => '간결하게';

  @override
  String get tab => '탭';

  @override
  String get list => '목록';

  @override
  String get delay => '지연';

  @override
  String get style => '스타일';

  @override
  String get size => '크기';

  @override
  String get sort => '정렬';

  @override
  String get columns => '열';

  @override
  String get proxyGroup => '프록시 그룹';

  @override
  String get go => '이동';

  @override
  String get externalLink => '외부 링크';

  @override
  String get autoCloseConnections => '연결 자동 종료';

  @override
  String get onlyStatisticsProxy => '프록시 트래픽만 집계';

  @override
  String get showNotificationStopAction => '알림에 중지 버튼 표시';

  @override
  String get pureBlackMode => '퓨어 블랙 모드';

  @override
  String get sidebar => '사이드바';

  @override
  String get backgroundBlur => '배경 흐림';

  @override
  String get liquidGlass => 'Liquid Glass';

  @override
  String get keepAliveIntervalDesc => 'TCP 킵얼라이브 간격';

  @override
  String get entries => '개 항목';

  @override
  String get local => '로컬';

  @override
  String get remote => '원격';

  @override
  String get mode => '모드';

  @override
  String get time => '시간';

  @override
  String get source => '소스';

  @override
  String get action => '동작';

  @override
  String get intelligentSelected => '스마트 선택';

  @override
  String get clipboardImport => '클립보드에서 가져오기';

  @override
  String get clipboardNoPackageNames => '클립보드에 유효한 패키지 이름이 없습니다';

  @override
  String get clipboardExport => '클립보드로 내보내기';

  @override
  String get layout => '레이아웃';

  @override
  String get tight => '좁게';

  @override
  String get standard => '표준';

  @override
  String get ultra => '최고';

  @override
  String get loose => '넓게';

  @override
  String get profilesSort => '정렬';

  @override
  String get start => '시작';

  @override
  String get runTime => '실행 시간';

  @override
  String get stop => '중지';

  @override
  String get key => '키';

  @override
  String get value => '값';

  @override
  String get options => '옵션';

  @override
  String get enabled => '사용';

  @override
  String get disabled => '사용 안 함';

  @override
  String get loopback => 'UWP 루프백 예외';

  @override
  String get providers => '외부 리소스';

  @override
  String get proxyProviders => '프록시 공급자';

  @override
  String get ruleProviders => '규칙 공급자';

  @override
  String get providerUrlTip => '원격 공급자만 지원합니다';

  @override
  String get ruleSetEmptyTip => '규칙 세트에 사용할 수 있는 항목이 없습니다';

  @override
  String get ruleSetMixedTip => '규칙 세트에 도메인과 IP 범위가 섞여 있어 유형을 판별할 수 없습니다';

  @override
  String get ruleSetInvalidTip => '이 mrs 파일을 읽을 수 없습니다';

  @override
  String get subscriptionInfo => '구독 정보';

  @override
  String get server => '서버';

  @override
  String get ntpInterval => '동기화 간격(분)';

  @override
  String get dialerProxy => '다이얼러 프록시';

  @override
  String get writeToSystem => '시스템에 기록';

  @override
  String get writeToSystemDesc => '시스템에 기록은 Android에서 적용되지 않습니다.';

  @override
  String get sniffer => '스니퍼';

  @override
  String get overrideDestination => '대상 덮어쓰기';

  @override
  String get forceDnsMapping => 'DNS 매핑 강제';

  @override
  String get parsePureIp => '순수 IP 분석';

  @override
  String get forceDomain => '강제 도메인';

  @override
  String get forceDomainDesc => '강제 도메인은 항상 스니핑합니다. 이미 도메인이 있는 다른 연결은 그대로 둡니다.';

  @override
  String get skipDomain => '건너뛸 도메인';

  @override
  String get skipSrcAddress => '건너뛸 출발지 주소';

  @override
  String get skipDstAddress => '건너뛸 목적지 주소';

  @override
  String get sniffProtocols => '프로토콜';

  @override
  String get ports => '포트';

  @override
  String get overrideEntries => '덮어쓰기 항목';

  @override
  String get addOverrideEntry => '덮어쓰기 항목 추가';

  @override
  String get dnsOverrideDesc => '추가한 항목은 URL 및 파일 프로필의 DNS를 대체합니다.';

  @override
  String get settingEntries => '설정';

  @override
  String get addSettingEntry => '설정 추가';

  @override
  String get profileSettingsDesc => '이 프로필에만 적용되며, 추가하지 않은 항목은 기본값을 사용합니다.';

  @override
  String get healthCheck => '상태 확인';

  @override
  String get discardChanges => '변경 사항을 취소하시겠습니까?';

  @override
  String get quickEdit => '빠른 편집';

  @override
  String get status => '상태';

  @override
  String get statusDesc => 'DNS를 끄면 시스템 DNS를 사용합니다.';

  @override
  String get respectRules => '규칙 준수';

  @override
  String get respectRulesDesc => '규칙 준수에는 Proxy Server Nameserver가 필요합니다.';

  @override
  String get dnsMode => 'DNS 모드';

  @override
  String get fakeipRange => 'Fake-IP 범위';

  @override
  String get fakeipFilter => 'Fake-IP 필터';

  @override
  String get useHosts => 'hosts 사용';

  @override
  String get useSystemHosts => '시스템 hosts 사용';

  @override
  String get fallbackFilter => '폴백 필터';

  @override
  String get domain => '도메인';

  @override
  String get listenRoutingMark => '수신 라우팅 마크';

  @override
  String get listenRoutingMarkDesc => '수신 라우팅 마크는 Linux에서만 작동합니다.';

  @override
  String get ipv6Timeout => 'IPv6 타임아웃(ms)';

  @override
  String get cacheAlgorithm => '캐시 알고리즘';

  @override
  String get cacheMaxSize => '캐시 크기';

  @override
  String get fakeipRange6 => 'Fake-IP 범위(IPv6)';

  @override
  String get fakeipFilterMode => 'Fake-IP 필터 모드';

  @override
  String get fakeipTtl => 'Fake-IP TTL';

  @override
  String get reset => '초기화';

  @override
  String get actionView => '표시/숨기기';

  @override
  String get actionStart => '시작/중지';

  @override
  String get actionMode => '모드 전환';

  @override
  String get actionProxy => '시스템 프록시';

  @override
  String get actionTun => 'TUN';

  @override
  String get actionRuleMode => '규칙 모드';

  @override
  String get actionGlobalMode => '전역 모드';

  @override
  String get actionDirectMode => '직접 모드';

  @override
  String get actionDelayTest => '모든 지연 테스트';

  @override
  String get actionUpdateProfiles => '프로필 업데이트';

  @override
  String get disclaimer => '면책 조항';

  @override
  String get disclaimerDesc =>
      'Myntra(이하 \"본 소프트웨어\")는 무료 오픈 소스 도구입니다. 사용하기 전에 무엇을 할 수 있고 무엇을 할 수 없는지, 어떤 책임이 본인에게 있는지 확인하세요.';

  @override
  String get disclaimerPointNoService =>
      '서버, 노드, 구독, 인터넷 접속 서비스를 제공하지 않습니다. 직접 준비해야 합니다.';

  @override
  String get disclaimerPointProhibited => '중국 본토에서의 사용과 모든 사기 및 악용을 금지합니다.';

  @override
  String get disclaimerPointLawful =>
      '거주지에서 합법적으로 사용할 수 있는지 먼저 확인하세요. 사용 방법과 그 결과는 본인의 책임입니다.';

  @override
  String get disclaimerPointNoGuarantee =>
      '실제 IP 주소가 노출될 가능성을 줄여 주지만, 익명성이나 계정이 정지되지 않는 것을 보장하지 않습니다.';

  @override
  String get disclaimerPointSystem =>
      '데스크톱 버전은 시스템의 네트워크와 방화벽 설정을 변경합니다. 보호가 켜져 있는 동안 컴퓨터가 인터넷에 연결되지 않을 수 있습니다.';

  @override
  String get disclaimerPointPrivacy => '개발자는 구독, 방문 기록, 로그를 수집하지 않습니다.';

  @override
  String get disclaimerSoftwareTitle => '어떤 소프트웨어인가요';

  @override
  String get disclaimerSoftwareContent =>
      '본 소프트웨어는 오픈 소스 네트워크 프록시 클라이언트입니다. 데스크톱 버전은 Concord 코어를, iOS 및 Android 버전은 mihomo 코어를 사용합니다. 구성 관리, 트래픽 분류와 전달, 킬 스위치, 지문 확인, 사용자 본인의 서버 관리를 위한 도구일 뿐입니다.\n\n프록시 서버, 노드, 구독, 네트워크 접속 서비스를 제공하지 않으며, 개발자는 이를 제공하는 누구와도 제휴, 대리 또는 보증 관계가 없습니다.\n\n공식 버전은 GitHub에서 무료로 배포합니다. 본 소프트웨어를 돈을 받고 팔거나 끼워 팔거나 상용 서비스로 만드는 행위는 개발자와 무관하며, 개발자는 이를 보증하거나 지원하거나 보장하지 않습니다.';

  @override
  String get disclaimerProhibitedTitle => '금지된 용도';

  @override
  String get disclaimerProhibitedContent =>
      '본 소프트웨어는 개인이 자신의 기기에서 개인 정보를 보호하기 위한 것입니다. 다음 용도는 모두 금지합니다.\n• 중국 본토에서의 사용.\n• 사기, 도박, 자금 세탁, 불법 정보 유포 및 그 밖에 현지 법률을 위반하는 활동.\n• 계정 대량 등록, 계정 육성이나 비축, 계정 풀 운영.\n• AI 모델 증류. 모델의 답변을 대량으로 수집해 다른 모델을 학습시키는 것을 포함합니다.\n• 계정의 매매, 대여, 공유 또는 API 재판매나 중계.\n• 서비스의 차단이나 악용 방지 조치 회피. 차단된 뒤 계정이나 IP 주소를 바꿔 계속 사용하는 것을 포함합니다.\n• 트래픽 조작, 허위 주문, 혜택 부정 수급, 크리덴셜 스터핑, 악의적인 스크래핑 등 자동화된 악용.\n\n개발자는 이러한 용도에 어떠한 도움도 제공하지 않습니다. 본 소프트웨어를 이렇게 사용하는 사람이 모든 법적 책임을 지며, 개발자는 이와 무관합니다.';

  @override
  String get disclaimerResponsibilityTitle => '사용자의 책임';

  @override
  String get disclaimerResponsibilityContent =>
      '사용하기 전에 거주 국가 또는 지역에서 합법적인지 직접 확인하고 현지 법률을 지키세요. 본 소프트웨어로 한 일과 그 결과에 대한 법적 책임은 사용자 본인에게 있습니다.\n\n서버, 구독, 노드, 구성, 규칙, 스크립트는 사용자가 직접 선택하고 추가합니다. 대부분 제3자가 제공하는 것이며, 개발자는 그 적법성, 정확성, 안전성, 안정성을 심사하거나 보장하지 않습니다. 트래픽은 사용자가 선택한 서버를 거치고, 서버 운영자는 어떤 사이트를 방문하는지 볼 수 있으므로 신뢰하는 서버만 사용하세요.\n\n제3자의 콘텐츠나 서비스로 인한 데이터 유출, 금전적 손실, 계정 정지 등의 손해는 사용자와 해당 제3자 사이에서 해결해야 하며, 개발자는 책임을 지지 않습니다.';

  @override
  String get disclaimerLimitsTitle => '보호할 수 없는 경우';

  @override
  String get disclaimerLimitsContent =>
      '킬 스위치와 지문 확인은 실제 IP 주소가 노출될 가능성을 줄여 줍니다. 그러나 익명성, 사이트나 서비스 또는 다른 사람이 사용자를 알아보지 못하는 것, 계정이 정지되지 않는 것을 보장하지는 않습니다.\n\n예를 들어 다음과 같은 경우에는 보호할 수 없습니다.\n• 관리자 권한이 있는 프로그램은 킬 스위치를 해제할 수 있습니다.\n• 중국 직결 모드에서는 직접 연결되는 사이트와 앱이 실제 IP 주소를 볼 수 있습니다.\n• 엄격 모드가 꺼져 있으면 연결을 끊거나 종료한 뒤 트래픽이 직접 나갑니다.\n• iOS 버전에는 엄격 모드가 없으며, 킬 스위치는 로컬 네트워크, 통화, 푸시 알림을 막지 않습니다. Android 버전에는 엄격 모드가 없으며, 킬 스위치는 시스템 설정에서 직접 켜야 합니다.\n• Android 휴대전화의 앱은 언어, 시간대, SIM 정보를 읽을 수 있고 VPN이 켜져 있는지도 알 수 있습니다. 계정이 정지될 수 있으므로 Android 휴대전화에서 AI 앱을 사용하는 것은 권장하지 않습니다.\n\n신원이 드러나면 신변이 위험해질 수 있는 경우 본 소프트웨어에만 의존하지 마세요.';

  @override
  String get disclaimerSystemTitle => '컴퓨터에 적용되는 변경';

  @override
  String get disclaimerSystemContent =>
      '데스크톱 버전은 관리자 권한이 필요하며 시스템의 네트워크와 방화벽 설정을 변경합니다. \"내 지문\"에서 조작하면 시간대, 언어, 지역, 컴퓨터 이름, 광고 설정도 변경합니다. 이러한 변경은 컴퓨터 전체에 적용됩니다.\n\n킬 스위치나 엄격 모드가 적용되는 동안에는 컴퓨터가 인터넷에 연결되지 않을 수 있습니다. 제거하기 전에 엄격 모드를 끄고 시스템의 일반적인 방법으로 제거하세요. 그러지 않으면 인터넷에 계속 연결되지 않을 수 있습니다. 복구 방법은 GitHub의 프로젝트 페이지에 있습니다.\n\n본 소프트웨어에서 서버를 관리하면 조작한 내용이 서버에 바로 적용됩니다. 중요한 데이터는 직접 백업하세요.';

  @override
  String get disclaimerWarrantyTitle => '보증 부인과 책임 제한';

  @override
  String get disclaimerWarrantyContent =>
      '본 소프트웨어는 “있는 그대로”, “이용 가능한 상태로” 제공되며, 상품성, 특정 목적에의 적합성, 비침해성, 중단 없는 이용 가능성, 오류 없음, 보안 취약점 없음에 대한 보증을 포함하되 이에 국한되지 않고 명시적이든 묵시적이든 어떠한 종류의 보증도 하지 않습니다.\n\n관련 법률이 허용하는 최대 범위에서, 개발자와 모든 기여자는 본 소프트웨어의 사용 또는 사용 불능으로 발생하는 직접, 간접, 부수적, 특별, 징벌적 또는 결과적 손해에 대해 책임을 지지 않습니다. 여기에는 데이터 손실, 기기 손상, 인터넷 연결 끊김, 실제 IP 주소 노출, 계정 정지, 사업 중단, 이익 손실 및 그로 인한 법적 분쟁이 포함되며 이에 국한되지 않고, 그러한 손해의 가능성을 사전에 통지받은 경우에도 마찬가지입니다.';

  @override
  String get disclaimerPrivacyTitle => '데이터와 개인정보';

  @override
  String get disclaimerPrivacyContent =>
      '개발자는 구독, 노드, 구성, 방문한 웹사이트, 연결 기록, 트래픽 내용, 로그를 수집하지 않으며 접근할 수도 없습니다. 이 데이터는 사용자의 기기에 저장되고, WebDAV 백업과 같은 기능을 직접 설정한 경우에만 사용자가 지정한 위치로 전송됩니다. 본 소프트웨어에는 분석 또는 비정상 종료 보고 서비스가 포함되어 있지 않습니다.\n\n일부 기능은 외부 네트워크에 접속합니다. 구독을 업데이트할 때는 사용자가 입력한 주소에, 업데이트를 확인할 때는 GitHub에, 출구 IP 조회나 네트워크 테스트, 지문 확인을 할 때는 제3자 사이트에, 서버를 관리할 때는 사용자 본인의 서버에 접속합니다. 상대방은 그때 사용 중인 IP 주소를 볼 수 있으며, 연결하지 않은 상태라면 그것이 실제 IP 주소입니다.';

  @override
  String get disclaimerLicenseTitle => '오픈 소스 라이선스와 본 고지';

  @override
  String get disclaimerLicenseContent =>
      '본 소프트웨어는 GPL-3.0 라이선스로 공개된 오픈 소스이며, 이 라이선스에 따라 실행, 연구, 수정, 배포할 수 있습니다. 본 소프트웨어나 그 수정본을 배포할 때는 마찬가지로 GPL-3.0으로 소스 코드를 제공하고 원래의 저작권 고지를 유지해야 합니다. 서드파티 구성 요소(Concord 및 mihomo 코어 포함)는 각자의 라이선스를 따릅니다. 다른 사람이 수정하거나 배포한 버전에서 생긴 문제에 대해 원저작자는 책임지지 않습니다.\n\n본 고지는 소프트웨어의 성격, 위험, 책임을 설명하는 것으로, GPL-3.0에 더해지는 추가 조항이 아니며 해당 라이선스가 부여하는 어떤 권리도 제한하지 않습니다. 둘이 다를 경우 GPL-3.0이 우선합니다. 본 고지는 버전에 따라 바뀔 수 있으며, 사용 중인 버전에 포함된 내용이 적용됩니다.';

  @override
  String get disclaimerConsentTip => '\"동의\"를 누르면 본 고지를 읽고 이해했음을 뜻합니다.';

  @override
  String get disclaimerRestateTitle => '한 문장 입력';

  @override
  String get disclaimerRestateTip => '이해했는지 확인하기 위해 아래 문장을 그대로 입력하세요.';

  @override
  String get disclaimerRestateStatement =>
      '본 소프트웨어는 노드나 접속 서비스를 제공하지 않습니다. 저는 법을 지키며 사용하고 그 결과에 책임을 집니다.';

  @override
  String get disclaimerRestateHint => '위 문장을 입력하세요';

  @override
  String get disclaimerRestateMismatch => '위 문장과 일치하지 않습니다';

  @override
  String get disclaimerAcknowledgeTitle => '마지막 확인';

  @override
  String get disclaimerAcknowledgeTip => '아래 문장을 읽고 체크하세요.';

  @override
  String get disclaimerAcknowledgeLabel => '이 문장을 이해했고 확인합니다';

  @override
  String get agree => '동의';

  @override
  String get hotkeyManagement => '단축키 관리';

  @override
  String get hotkeyDesc => '전역 단축키는 창이 숨겨져 있어도 작동합니다. 동작을 눌러 키 조합을 기록하세요.';

  @override
  String get hotkeyNotSet => '설정 안 됨';

  @override
  String get pressKeyboard => '키 조합을 누르세요';

  @override
  String hotkeyNeedsModifier(Object modifiers) {
    return '$modifiers 중 하나 이상을 포함하세요';
  }

  @override
  String hotkeyConflictWith(Object action) {
    return '이미 “$action”에서 사용 중입니다. 저장하면 이쪽으로 옮겨집니다.';
  }

  @override
  String get hotkeyUnavailable => '등록되지 않음: 다른 앱이 사용 중일 수 있습니다';

  @override
  String get remove => '제거';

  @override
  String get noNetwork => '네트워크 없음';

  @override
  String get exportLogs => '로그 내보내기';

  @override
  String get exportDiagnostics => '진단 정보 내보내기';

  @override
  String get exportDiagnosticsDesc =>
      '문제 신고용 로그와 상태. 구독 링크, IP, 비밀번호는 빼고 방문한 도메인은 포함합니다';

  @override
  String get exportSuccess => '내보내기 완료';

  @override
  String get iconStyle => '아이콘 스타일';

  @override
  String get iconStyleFilled => '채움';

  @override
  String get iconStylePlain => '기본';

  @override
  String get iconStyleHidden => '숨김';

  @override
  String get filter => '필터';

  @override
  String get hideTimeoutProxies => '시간 초과된 프록시 숨기기';

  @override
  String get stackMode => '스택 모드';

  @override
  String get network => '네트워크';

  @override
  String get bypassDomain => '우회 도메인';

  @override
  String get pacMode => 'PAC 모드';

  @override
  String get pacScript => 'PAC 스크립트';

  @override
  String get bypassDomainDesc => '우회 도메인은 시스템 프록시가 켜져 있을 때만 적용됩니다.';

  @override
  String get bypassLocalWindowsOnly => 'Windows 전용: 점이 없는 호스트 이름';

  @override
  String get resetTip => '초기화하시겠습니까?';

  @override
  String get icon => '아이콘';

  @override
  String get noData => '데이터 없음';

  @override
  String get fontFamily => '글꼴';

  @override
  String get installedFonts => '설치된 글꼴';

  @override
  String get toggle => '전환';

  @override
  String get system => '시스템';

  @override
  String get routeAddress => '라우팅 주소';

  @override
  String get interfaceNameMode => '아웃바운드 인터페이스';

  @override
  String get interfaceNameModeClear => '지정 안 함';

  @override
  String get interfaceNameModeFollow => '구성 따르기';

  @override
  String get interfaceNameModeCustom => '사용자 지정';

  @override
  String get interfaceName => '인터페이스 이름';

  @override
  String get copyEnvVar => '환경 변수 복사';

  @override
  String get memoryInfo => '메모리 정보';

  @override
  String get total => '합계';

  @override
  String get releaseMemory => '메모리 해제';

  @override
  String get memoryCoreHeapInuse => '사용 중인 힙';

  @override
  String get memoryCoreHeapIdle => '유휴 힙';

  @override
  String get memoryCoreStack => '고루틴 스택';

  @override
  String get memoryCoreRuntime => '런타임 오버헤드';

  @override
  String get memoryCoreNotRunning => '코어가 실행 중이 아닙니다';

  @override
  String get memoryAppResident => '상주 메모리';

  @override
  String get memoryAppShared => '앱 및 공유';

  @override
  String get memoryEstimateDesc =>
      '프로세스 상주 메모리로 추정한 값이며 시스템에 표시되는 값과 다를 수 있습니다.';

  @override
  String get memoryEstimateSharedDesc =>
      '코어는 앱 프로세스 안에서 실행됩니다. 코어의 점유량은 런타임 통계로 추정하며, 나머지는 앱 및 공유 메모리로 집계합니다.';

  @override
  String get memoryReleased => '메모리를 해제했습니다';

  @override
  String memoryReleasedSize(Object size) {
    return '$size 해제됨';
  }

  @override
  String get releaseMemoryFailed => '메모리를 해제하지 못했습니다';

  @override
  String get dialog => '대화상자';

  @override
  String get cancel => '취소';

  @override
  String get fileIsUpdate => '파일이 수정되었습니다. 변경 사항을 저장하시겠습니까?';

  @override
  String get profileHasUpdate => '프로필이 수정되었습니다. 자동 업데이트를 끄시겠습니까?';

  @override
  String get hasCacheChange => '변경 사항을 캐시하시겠습니까?';

  @override
  String get copySuccess => '복사했습니다';

  @override
  String get copyLink => '링크 복사';

  @override
  String get exportFile => '파일 내보내기';

  @override
  String get cacheCorrupt => '캐시가 손상되었습니다. 지우시겠습니까?';

  @override
  String get detectionTip => '서드파티 API에 의존하므로 참고용으로만 사용하세요';

  @override
  String get listen => '수신';

  @override
  String get undo => '실행 취소';

  @override
  String get redo => '다시 실행';

  @override
  String get lineWrap => '자동 줄 바꿈';

  @override
  String get none => '없음';

  @override
  String get advancedConfig => '고급 구성';

  @override
  String get addRule => '규칙 추가';

  @override
  String get content => '내용';

  @override
  String get ruleTarget => '규칙 대상';

  @override
  String get exitDefault => '기본값';

  @override
  String get customExit => '사용자 지정 출구';

  @override
  String get inputExitName => '출구 이름을 입력하세요';

  @override
  String get scriptFailed => '스크립트 실행에 실패했습니다';

  @override
  String get sourceIp => '출발지 IP';

  @override
  String get noResolve => 'IP 확인 안 함';

  @override
  String get saveChanges => '변경 사항을 저장하시겠습니까?';

  @override
  String get applyNow => '지금 적용';

  @override
  String get applied => '적용했습니다';

  @override
  String get cannotSave => '저장할 수 없음';

  @override
  String get navigationBarStyle => '하단 바';

  @override
  String get floating => '플로팅';

  @override
  String get docked => '고정';

  @override
  String get slide => '슬라이드';

  @override
  String get fade => '페이드';

  @override
  String get pureBlack => '퓨어 블랙';

  @override
  String get customColor => '사용자 지정 색상';

  @override
  String get colorStyle => '색상 스타일';

  @override
  String get grid => '격자';

  @override
  String get spectrum => '스펙트럼';

  @override
  String get sliders => '슬라이더';

  @override
  String get hue => '색조';

  @override
  String get saturation => '채도';

  @override
  String get brightness => '밝기';

  @override
  String get hex => '16진수';

  @override
  String get monochromeScheme => '모노크롬';

  @override
  String get vividStyle => '선명';

  @override
  String get tintedStyle => '틴트';

  @override
  String get softStyle => '부드러움';

  @override
  String get developerMode => '개발자 모드';

  @override
  String get developerModeEnableTip => '개발자 모드가 켜졌습니다.';

  @override
  String get messageTest => '메시지 테스트';

  @override
  String get messageTestTip => '이것은 메시지입니다.';

  @override
  String get crashTest => '비정상 종료 테스트';

  @override
  String get crashDetected => '비정상 종료 감지됨';

  @override
  String crashDetectedTip(Object name) {
    return '앱이 두 번 연속 시작을 완료하지 못했습니다. 반복을 끊기 위해 프로필 $name의 선택을 해제하고 자동 설정을 건너뛰었습니다. 언제든지 다시 선택할 수 있습니다.';
  }

  @override
  String get launchInterrupted => '시작이 완료되지 않음';

  @override
  String get launchInterruptedTip =>
      '지난번 시작하는 중에 앱이 예기치 않게 종료되었습니다. 이번 실행에서는 자동 설정을 건너뛰었으니 직접 시작하여 다시 시도하세요.';

  @override
  String get clearData => '데이터 지우기';

  @override
  String get textScale => '글자 크기 조절';

  @override
  String get textScalePreview => '앱의 글자가 이렇게 표시됩니다';

  @override
  String get followSystem => '시스템 설정 따르기';

  @override
  String get internet => '인터넷';

  @override
  String get systemApp => '시스템 앱';

  @override
  String get noNetworkApp => '네트워크 미사용 앱';

  @override
  String get restoreStrategy => '복원 방식';

  @override
  String get restoreStrategyOverride => '덮어쓰기';

  @override
  String get restoreStrategyCompatible => '호환';

  @override
  String get logsTest => '로그 테스트';

  @override
  String emptyTip(Object label) {
    return '$label을(를) 입력하세요';
  }

  @override
  String urlTip(Object label) {
    return '$label은(는) URL이어야 합니다';
  }

  @override
  String get invalidLinkTip => '구독 링크 또는 프록시 공유 링크가 아닙니다';

  @override
  String numberTip(Object label) {
    return '$label은(는) 숫자여야 합니다';
  }

  @override
  String numberRangeTip(Object label, Object min, Object max) {
    return '$label은(는) $min에서 $max 사이여야 합니다';
  }

  @override
  String get interval => '간격';

  @override
  String existsTip(Object label) {
    return '$label이(가) 이미 있습니다';
  }

  @override
  String maxLengthTip(Object label, Object max) {
    return '$label은(는) 최대 $max자까지 입력할 수 있습니다';
  }

  @override
  String get singleImport => '개별 가져오기';

  @override
  String get batchImport => '일괄 가져오기';

  @override
  String get batchUrlInputTip => '한 줄에 URL 하나씩';

  @override
  String get batchLinkInputTip => '한 줄에 링크 하나씩';

  @override
  String batchPreviewTip(Object count, Object skipped) {
    return '추가 $count개, 이미 있어서 건너뜀 $skipped개';
  }

  @override
  String lineIssueTip(Object line, Object message) {
    return '$line행: $message';
  }

  @override
  String singleValueTip(Object label) {
    return '$label은(는) 하나만 입력해야 합니다';
  }

  @override
  String deleteTip(Object label) {
    return '이 $label을(를) 삭제하시겠습니까?';
  }

  @override
  String deleteMultipTip(Object label) {
    return '선택한 $label을(를) 삭제하시겠습니까?';
  }

  @override
  String nullTip(Object label) {
    return '$label이(가) 아직 없습니다';
  }

  @override
  String get script => '스크립트';

  @override
  String get color => '색상';

  @override
  String get unnamed => '이름 없음';

  @override
  String get pleaseEnterScriptName => '스크립트 이름을 입력하세요';

  @override
  String get mixedPort => '혼합 포트';

  @override
  String get localPort => '로컬 프록시 포트';

  @override
  String get localPortDesc =>
      '로컬 프록시 포트는 기본적으로 닫혀 있습니다. 다른 앱에 프록시 주소를 직접 입력할 때만 켜세요.';

  @override
  String get localPortSystemProxy => '시스템 프록시가 사용 중입니다';

  @override
  String get localPortClosed => '로컬 프록시 포트가 닫혀 있습니다. ‘일반’ 설정에서 열 수 있습니다.';

  @override
  String get socksPort => 'SOCKS 포트';

  @override
  String get redirPort => 'Redir 포트';

  @override
  String get tproxyPort => 'TProxy 포트';

  @override
  String portTip(Object label) {
    return '$label은(는) 1024에서 49151 사이여야 합니다';
  }

  @override
  String get portConflictTip => '다른 포트를 입력하세요';

  @override
  String get import => '가져오기';

  @override
  String get importFile => '파일에서 가져오기';

  @override
  String get importUrl => 'URL에서 가져오기';

  @override
  String get startFromScratch => '처음부터 시작';

  @override
  String details(Object label) {
    return '$label 상세 정보';
  }

  @override
  String get creationTime => '생성 시간';

  @override
  String get process => '프로세스';

  @override
  String get host => '호스트';

  @override
  String get destination => '목적지';

  @override
  String get destinationIPASN => '목적지 IP ASN';

  @override
  String get specialProxy => '특수 프록시';

  @override
  String get specialRules => '특수 규칙';

  @override
  String get remoteDestination => '원격 목적지';

  @override
  String get networkType => '네트워크 유형';

  @override
  String get proxyChains => '프록시 체인';

  @override
  String get log => '로그';

  @override
  String get connection => '연결';

  @override
  String get request => '요청';

  @override
  String get connected => '연결됨';

  @override
  String get disconnected => '연결 끊김';

  @override
  String get connecting => '연결 중…';

  @override
  String get restartCoreTip => '코어를 다시 시작하시겠습니까?';

  @override
  String get forceRestartCoreTip => '코어를 강제로 다시 시작하시겠습니까?';

  @override
  String get dnsHijacking => 'DNS 하이재킹';

  @override
  String get coreStatus => '코어 상태';

  @override
  String get appendSystemDns => '시스템 DNS 추가';

  @override
  String get editRule => '규칙 편집';

  @override
  String get addedRules => '추가한 규칙';

  @override
  String get addedRulesAfterScript => '스크립트 실행 후 프로필 규칙 앞에 삽입됩니다';

  @override
  String get controlGlobalAddedRules => '전역 추가 규칙 관리';

  @override
  String get quickActions => '빠른 작업';

  @override
  String get rulePresetBlockQuic => 'QUIC 차단';

  @override
  String get rulePresetBlockStun => 'STUN 차단';

  @override
  String get rulePresetBlockDot => 'DNS over TLS 차단';

  @override
  String get rulePresetBlockLoopback => '프록시 루프백 차단';

  @override
  String get rulePresetSystemServicesDirect => 'Apple 및 Microsoft 직접 연결';

  @override
  String get rulePresetBittorrentDirect => 'BitTorrent 직접 연결';

  @override
  String get rulePresetLanDirect => 'LAN 직접 연결';

  @override
  String get extendScript => '확장 스크립트';

  @override
  String get goToConfigureScript => '스크립트 구성으로 이동';

  @override
  String get goToConfigureAddedRules => '추가한 규칙 구성으로 이동';

  @override
  String get editGlobalRules => '전역 규칙 편집';

  @override
  String get confirmForceCrashCore => '코어를 강제로 비정상 종료시키시겠습니까?';

  @override
  String get confirmClearAllData => '모든 데이터를 지우시겠습니까?';

  @override
  String get loading => '로드 중…';

  @override
  String yearsAgo(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count년 전',
    );
    return '$_temp0';
  }

  @override
  String monthsAgo(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count개월 전',
    );
    return '$_temp0';
  }

  @override
  String daysAgo(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count일 전',
    );
    return '$_temp0';
  }

  @override
  String hoursAgo(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count시간 전',
    );
    return '$_temp0';
  }

  @override
  String minutesAgo(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count분 전',
    );
    return '$_temp0';
  }

  @override
  String get justNow => '방금';

  @override
  String yearsAgoShort(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count년 전',
    );
    return '$_temp0';
  }

  @override
  String monthsAgoShort(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count개월 전',
    );
    return '$_temp0';
  }

  @override
  String daysAgoShort(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count일 전',
    );
    return '$_temp0';
  }

  @override
  String hoursAgoShort(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count시간 전',
    );
    return '$_temp0';
  }

  @override
  String minutesAgoShort(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count분 전',
    );
    return '$_temp0';
  }

  @override
  String get noLongerRemind => '다시 알리지 않음';

  @override
  String get turnOn => '켜기';

  @override
  String get turningOn => '켜는 중…';

  @override
  String get turningOff => '끄는 중…';

  @override
  String get turnOff => '끄기';

  @override
  String get vpnConfigChangeDetected => 'VPN 관련 구성이 변경되었습니다. 눌러서 재시작';

  @override
  String get restart => '다시 시작';

  @override
  String get speedStatistics => '속도 통계';

  @override
  String get resetPageChangesTip => '이 페이지에 변경 사항이 있습니다. 초기화하시겠습니까?';

  @override
  String get customProfile => '사용자 지정';

  @override
  String get customResources => '사용자 지정';

  @override
  String get unknownNetworkError => '알 수 없는 네트워크 오류';

  @override
  String get backupFromNewerVersion =>
      '이 백업은 더 최신 버전의 앱에서 만들어졌습니다. 복원하기 전에 앱을 업데이트하세요';

  @override
  String get networkTimeoutError => '요청 시간이 초과되었습니다. 네트워크나 프록시를 확인한 후 다시 시도하세요';

  @override
  String get networkHostLookupError =>
      '서버 주소를 확인할 수 없습니다. URL이 올바른지, DNS가 정상인지 확인하세요';

  @override
  String get monochromeIcon => '모노크롬 아이콘';

  @override
  String get networkConnectionError =>
      '서버에 연결할 수 없습니다. 네트워크 연결이나 프록시 설정을 확인하세요';

  @override
  String get networkTlsError =>
      '보안 연결에 실패했습니다. 서버 인증서가 올바르지 않거나 연결이 가로채이고 있을 수 있습니다';

  @override
  String get networkCancelledError => '요청이 취소되었습니다';

  @override
  String networkAccessDeniedError(Object code) {
    return '서버가 접근을 거부했습니다(HTTP $code). 링크가 만료되었거나 자격 증명이 잘못되었을 수 있습니다';
  }

  @override
  String networkNotFoundError(Object code) {
    return '이 주소에서 아무것도 찾지 못했습니다(HTTP $code). URL이 올바른지 확인하세요';
  }

  @override
  String get networkRateLimitedError => '요청이 너무 많습니다(HTTP 429). 잠시 후 다시 시도하세요';

  @override
  String networkServerError(Object code) {
    return '서버에 문제가 발생했습니다(HTTP $code). 나중에 다시 시도하세요';
  }

  @override
  String networkBadResponseError(Object code) {
    return '서버가 요청을 거부했습니다(HTTP $code)';
  }

  @override
  String networkRequestFailed(Object detail) {
    return '네트워크 요청 실패: $detail';
  }

  @override
  String get noRouteStopped => '연결되어 있지 않습니다. 연결한 후 다시 시도하세요';

  @override
  String get noRouteStarting => '아직 연결이 끝나지 않았습니다. 연결된 후 다시 시도하세요';

  @override
  String get noRouteGuarded => '킬 스위치가 네트워크를 차단하고 있습니다. 다시 연결한 후 시도하세요';

  @override
  String get noRouteStrict =>
      '엄격 모드가 네트워크를 차단하고 있습니다. 먼저 연결하거나 직접 연결을 잠시 허용하세요';

  @override
  String get noRouteRedirected =>
      '서버가 다른 주소로 이동시켜 직접 연결하지 않았습니다. 연결한 후 다시 시도하세요';

  @override
  String get directRefreshConfirm => '연결하지 않고 새로 고치면 서비스 업체에 실제 IP가 보입니다.';

  @override
  String get directUpdateCheckConfirm => '연결하지 않고 확인하면 GitHub에 실제 IP가 보입니다.';

  @override
  String get goDirectOnce => '이번만 직접 연결';

  @override
  String get invalidBackupFile => '올바르지 않은 백업 파일';

  @override
  String get pruneCache => '캐시 정리';

  @override
  String get backupAndRestore => '백업 및 복원';

  @override
  String get restore => '복원';

  @override
  String get restoreSuccess => '복원 완료';

  @override
  String get restoreOnlyConfig => '프로필만 복원';

  @override
  String get restoreAllData => '모든 데이터 복원';

  @override
  String get restoreOnlyServers => '서버만 복원';

  @override
  String get restoreNoServers => '이 백업에는 서버가 없습니다';

  @override
  String get restoreUnreadableRows =>
      '이 백업에는 현재 버전에서 읽을 수 없는 내용이 있어 덮어쓰면 기기에 있는 해당 데이터가 삭제됩니다. 복원 방식을 ‘호환’으로 바꾼 뒤 다시 시도하세요';

  @override
  String get backupPanelPairings => '서버 연결 정보 포함';

  @override
  String get backupPanelPairingsDesc =>
      '백업에는 항상 서버 목록이 들어갑니다. 켜면 서버 연결에 쓰는 토큰과 키도 백업 비밀번호로 암호화해 함께 넣으므로, 복원한 뒤 다시 연결하지 않아도 됩니다.';

  @override
  String get backupPassword => '백업 비밀번호';

  @override
  String get backupPasswordRepeat => '비밀번호 확인';

  @override
  String get backupPasswordRule => '8자 이상';

  @override
  String get backupPasswordShort => '백업 비밀번호는 8자 이상이어야 합니다';

  @override
  String get backupPasswordMismatch => '비밀번호가 일치하지 않습니다';

  @override
  String get backupPasswordNote =>
      'Myntra는 이 비밀번호를 저장하지 않습니다. 잊어버리면 백업에 든 서버 연결 정보를 열 수 없습니다.';

  @override
  String get backupPasswordWrong => '백업 비밀번호가 맞지 않습니다';

  @override
  String get restorePanelPairingsDesc =>
      '이 백업에는 비밀번호로 암호화된 서버 연결 정보가 들어 있습니다. 비밀번호를 입력하면 함께 복원하고, 건너뛰면 서버 목록만 복원하며 해당 서버는 다시 연결해야 합니다.';

  @override
  String get restorePanelPairingsSkip => '건너뛰기';

  @override
  String get addProfile => '서버 추가';

  @override
  String get delayTest => '지연 테스트';

  @override
  String get proxyGroupEmpty => '프록시 그룹이 비어 있습니다';

  @override
  String get confirmExitWindow => '현재 창을 닫으시겠습니까?';

  @override
  String get optional => '선택 사항';

  @override
  String get maxFailedTimes => '최대 실패 횟수';

  @override
  String get testInterval => '테스트 간격';

  @override
  String get excludeFilter => '제외 필터';

  @override
  String get expectedStatus => '예상 상태';

  @override
  String get strategy => '전략';

  @override
  String get tolerance => '허용 오차';

  @override
  String get inputProxyGroupName => '프록시 그룹 이름을 입력하세요';

  @override
  String get helperCorruptTip =>
      '헬퍼 서비스를 사용할 수 없어 TUN 모드를 켤 수 없습니다. Myntra를 다시 설치하여 복구하세요.';

  @override
  String get tunAuthorizationFailed =>
      'Myntra 코어에 관리자 권한이 없어 보호가 작동하지 않습니다. 눌러서 다시 승인하세요.';

  @override
  String get sudoPasswordTitle => 'sudo 비밀번호를 입력하세요';

  @override
  String coreBlockedByPolicyTip(Object code) {
    return 'Windows에서 MyntraCore.exe 실행을 거부했습니다(오류 $code). Smart App Control이나 AppLocker와 같은 앱 제어 정책이 서명되지 않은 프로그램을 차단합니다. 해당 정책에서 Myntra를 허용하거나 정책을 끈 후 다시 시도하세요.';
  }

  @override
  String get coreBlockedBySmartAppControlTip =>
      '서명되지 않아 Windows Smart App Control이 MyntraCore.exe를 차단했습니다. Windows 보안 → 앱 및 브라우저 컨트롤 → Smart App Control 설정에서 끔을 선택한 후 Myntra를 다시 시작하세요. Smart App Control은 Windows를 다시 설치하지 않으면 다시 켤 수 없습니다.';

  @override
  String get hideFromList => '목록에서 숨기기';

  @override
  String get testWhenUsed => '사용할 때 테스트';

  @override
  String get disableUDP => 'UDP 사용 안 함';

  @override
  String get confirmDeleteProxyGroup => '이 프록시 그룹을 삭제하시겠습니까?';

  @override
  String get ruleEmpty => '규칙이 비어 있습니다';

  @override
  String get inputRuleContent => '규칙 내용을 입력하세요';

  @override
  String get ruleSet => '규칙 세트';

  @override
  String get selectRuleSet => '규칙 세트를 선택하세요';

  @override
  String get splitStrategy => '분할 전략';

  @override
  String get selectSplitStrategy => '분할 전략을 선택하세요';

  @override
  String get noResolveHostname => '호스트 이름 확인 안 함';

  @override
  String get matchSourceIp => '출발지 IP 일치';

  @override
  String get basicInfo => '기본 정보';

  @override
  String get additionalParameters => '추가 매개변수';

  @override
  String get proxyType => '프록시 유형';

  @override
  String get basicStrategy => '기본 전략';

  @override
  String get editProxy => '프록시 편집';

  @override
  String get addNodes => '노드 추가';

  @override
  String get addProxyGroup => '프록시 그룹 추가';

  @override
  String get editProxyGroup => '프록시 그룹 편집';

  @override
  String get iconUrl => '아이콘 URL';

  @override
  String get iconRecords => '아이콘 기록';

  @override
  String get custom => '사용자 지정';

  @override
  String get ruleActionDomainDesc => '전체 도메인 일치';

  @override
  String get ruleActionDomainSuffixDesc => '도메인 접미사 일치';

  @override
  String get ruleActionDomainKeywordDesc => '도메인 키워드 일치';

  @override
  String get ruleActionDomainRegexDesc => '도메인 정규식 일치';

  @override
  String get ruleActionDomainWildcardDesc => '와일드카드 일치, *와 ?만 지원';

  @override
  String get ruleActionGeositeDesc => 'Geosite의 도메인 일치';

  @override
  String get ruleActionIpCidrDesc => 'IP 주소 범위 일치';

  @override
  String get ruleActionIpCidr6Desc => 'IP 주소 범위 일치, IP-CIDR6는 별칭일 뿐입니다';

  @override
  String get ruleActionIpSuffixDesc => 'IP 접미사 범위 일치';

  @override
  String get ruleActionIpAsnDesc => 'IP의 ASN 일치';

  @override
  String get ruleActionGeoipDesc => 'IP의 국가 코드 일치';

  @override
  String get ruleActionSrcGeoipDesc => '출발지 IP의 국가 코드 일치';

  @override
  String get ruleActionSrcIpAsnDesc => '출발지 IP의 ASN 일치';

  @override
  String get ruleActionSrcIpCidrDesc => '출발지 IP 주소 범위 일치';

  @override
  String get ruleActionSrcIpSuffixDesc => '출발지 IP 접미사 범위 일치';

  @override
  String get ruleActionDstPortDesc => '목적지 포트 범위 일치';

  @override
  String get ruleActionSrcPortDesc => '출발지 포트 범위 일치';

  @override
  String get ruleActionInPortDesc => '인바운드 포트 일치';

  @override
  String get ruleActionInTypeDesc => '인바운드 유형 일치';

  @override
  String get ruleActionInUserDesc => '인바운드 사용자 이름 일치, 여러 사용자 이름은 /로 구분';

  @override
  String get ruleActionInNameDesc => '인바운드 이름 일치';

  @override
  String get ruleActionRematchNameDesc => '리매치 이름 일치, 여러 이름은 /로 구분';

  @override
  String get ruleActionProcessPathDesc => '전체 프로세스 경로로 일치';

  @override
  String get ruleActionProcessPathRegexDesc => '프로세스 경로 정규식으로 일치';

  @override
  String get ruleActionProcessPathWildcardDesc => '프로세스 경로 와일드카드로 일치, *와 ?만 지원';

  @override
  String get ruleActionProcessNameDesc => '프로세스 이름으로 일치, Android에서는 패키지 이름과 일치';

  @override
  String get ruleActionProcessNameRegexDesc =>
      '프로세스 이름 정규식으로 일치, Android에서는 패키지 이름과 일치';

  @override
  String get ruleActionProcessNameWildcardDesc => '프로세스 이름 와일드카드로 일치, *와 ?만 지원';

  @override
  String get ruleActionUidDesc => 'Linux 사용자 ID 일치';

  @override
  String get ruleActionNetworkDesc => 'TCP 또는 UDP 일치';

  @override
  String get ruleActionDscpDesc => 'DSCP 마크 일치(tproxy UDP 인바운드 전용)';

  @override
  String get ruleActionRuleSetDesc => '규칙 세트 참조, rule-providers 필요';

  @override
  String get ruleActionAndDesc => '논리 규칙 AND';

  @override
  String get ruleActionOrDesc => '논리 규칙 OR';

  @override
  String get ruleActionNotDesc => '논리 규칙 NOT';

  @override
  String get ruleActionSubRuleDesc => '하위 규칙으로 일치, 괄호에 유의';

  @override
  String get ruleActionMatchDesc => '모든 요청과 일치, 조건 불필요';

  @override
  String get contentNotEmpty => '내용을 입력하세요';

  @override
  String get splitStrategyNotEmpty => '분할 전략을 입력하세요';

  @override
  String get timeout => '시간 초과';

  @override
  String get delayFailed => '실패';

  @override
  String invalidSubRule(Object subRule) {
    return '올바르지 않은 SUB_RULE: $subRule';
  }

  @override
  String invalidPolicy(Object target) {
    return '올바르지 않은 정책: $target';
  }

  @override
  String invalidProxyProvider(Object providerName) {
    return '올바르지 않은 프록시 공급자: $providerName';
  }

  @override
  String invalidRuleSet(Object ruleSet) {
    return '올바르지 않은 규칙 세트: $ruleSet';
  }

  @override
  String get invalidNetworkContent => 'tcp 또는 udp만 지원합니다';

  @override
  String get invalidRangeContent => '80 또는 8000-9000과 같은 숫자나 범위를 /로 구분하여 입력하세요';

  @override
  String get invalidDscpContent => 'DSCP 마크는 63을 넘을 수 없습니다';

  @override
  String get invalidCidrContent => '192.168.0.0/16과 같은 CIDR 형식의 IP 범위를 입력하세요';

  @override
  String get invalidPortRangeContent => '443 또는 8000-9000과 같은 포트나 범위를 입력하세요';

  @override
  String get invalidHostContent => '도메인 또는 IP 주소를 입력하세요';

  @override
  String get invalidListenContent => '0.0.0.0:1053과 같은 주소와 포트를 입력하세요';

  @override
  String invalidProxy(Object proxyName) {
    return '올바르지 않은 프록시: $proxyName';
  }

  @override
  String get locationPermissionRequired => '위치 권한 필요';

  @override
  String locationPermissionGuide(Object appName) {
    return '1. 시스템 설정 > 개인정보 보호 및 보안을 엽니다\n2. 위치 서비스를 선택합니다\n3. 목록에서 $appName을(를) 찾아 체크합니다\n\n완료되면 앱으로 돌아와 계속하세요. 협조해 주셔서 감사합니다.';
  }

  @override
  String get prerequisites => '사전 요건';

  @override
  String get ignoreBatteryOptimization => '배터리 최적화 무시';

  @override
  String get locationPermission => '위치 권한';

  @override
  String get locationPermissionDesc =>
      '시스템에서 Wi-Fi 이름을 읽으려면 위치 권한이 필요합니다. Android에서는 “항상 허용”을 선택해야 하며, 그렇지 않으면 앱이 백그라운드에 있을 때 Wi-Fi 이름을 읽을 수 없습니다.';

  @override
  String get excludeSsids => '제외할 SSID';

  @override
  String get excludeSsidsDesc => '제외 SSID의 Wi-Fi에 연결되면 앱의 실행 상태가 자동으로 전환됩니다.';

  @override
  String get ssidsEmpty => 'SSID가 비어 있습니다';

  @override
  String get onDemand => '필요 시 실행';

  @override
  String get locationPermissionDeniedMessage =>
      '위치 권한이 거부되어 현재 Wi-Fi 이름을 읽을 수 없습니다. 시스템 설정에서 위치 권한을 직접 켜 주세요.';

  @override
  String get addSsid => 'SSID 추가';

  @override
  String get editSsid => 'SSID 편집';

  @override
  String get authorized => '허용됨';

  @override
  String get tapToAuthorize => '눌러서 허용';

  @override
  String get suspended => '일시 중지됨…';

  @override
  String get minutes => '분';

  @override
  String secondsCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count초',
    );
    return '$_temp0';
  }

  @override
  String proxiesCount(num count, Object label) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '프록시 $label개',
    );
    return '$_temp0';
  }

  @override
  String rulesCount(num count, Object label) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '규칙 $label개',
    );
    return '$_temp0';
  }

  @override
  String proxyGroupsCount(num count, Object label) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '프록시 그룹 $label개',
    );
    return '$_temp0';
  }

  @override
  String get changelogBreaking => '호환성 변경';

  @override
  String get changelogFeatures => '새로운 기능';

  @override
  String get changelogFixes => '버그 수정';

  @override
  String get changelogPerformance => '성능';

  @override
  String get changelogReverts => '되돌림';

  @override
  String get close => '닫기';

  @override
  String get back => '뒤로';

  @override
  String get minimize => '최소화';

  @override
  String get maximize => '최대화';

  @override
  String get unmaximize => '이전 크기로 복원';

  @override
  String get pinWindow => '창 고정';

  @override
  String get unpinWindow => '창 고정 해제';

  @override
  String get exitFullScreen => '전체 화면 종료';

  @override
  String get torch => '손전등';

  @override
  String get pickFromAlbum => '앨범에서 선택';

  @override
  String get scrollToSelected => '선택 항목으로 스크롤';

  @override
  String get showMore => '펼치기';

  @override
  String get showLess => '접기';

  @override
  String get previousMatch => '이전 결과';

  @override
  String get nextMatch => '다음 결과';

  @override
  String get clearSearch => '검색 지우기';

  @override
  String get noSearchResults => '일치하는 결과 없음';

  @override
  String get noActiveConnections => '활성 연결이 없습니다';

  @override
  String get noFailedConnections => '실패한 연결이 없습니다';

  @override
  String get noFailedDnsQueries => '실패한 DNS 쿼리가 없습니다';

  @override
  String get noCachedDnsQueries => '캐시에서 응답한 DNS 쿼리가 없습니다';

  @override
  String get noFailedHttpRequests => '실패한 HTTP 요청이 없습니다';

  @override
  String get noRewrittenHttpRequests => '재작성된 HTTP 요청이 없습니다';

  @override
  String get showPassword => '비밀번호 표시';

  @override
  String get hidePassword => '비밀번호 숨기기';

  @override
  String get authorize => '허용';

  @override
  String get installedAppsPermissionRequired => '앱 목록 권한 필요';

  @override
  String get installedAppsPermissionDesc =>
      '이 시스템은 권한을 허용하기 전까지 설치된 앱 목록을 숨깁니다. 앱별 프록시를 구성하려면 권한을 허용하세요.';

  @override
  String get installedAppsPermissionDeniedMessage =>
      '앱 목록 권한이 거부되어 설치된 앱을 표시할 수 없습니다. 시스템 설정에서 직접 허용해 주세요.';

  @override
  String get outboundIp => '아웃바운드 IP';

  @override
  String get ipAddress => 'IP 주소';

  @override
  String get ipQualityLevel => '등급';

  @override
  String get ipQualityGood => '양호';

  @override
  String get ipQualityNormal => '보통';

  @override
  String get ipQualityRisky => '위험';

  @override
  String get ipType => '유형';

  @override
  String get ipTypeResidential => '가정용';

  @override
  String get ipTypeMobile => '모바일 네트워크';

  @override
  String get ipTypeBusiness => '기업용';

  @override
  String get ipTypeHosting => '데이터 센터';

  @override
  String get ipFlags => '플래그';

  @override
  String get ipFlagProxy => '프록시';

  @override
  String get ipFlagVpn => 'VPN';

  @override
  String get ipFlagTor => 'Tor';

  @override
  String get ipFlagAbuser => '악용 이력';

  @override
  String get ipOrganization => '조직';

  @override
  String get ipAsn => 'ASN';

  @override
  String get ipQualitySource => '응답 출처';

  @override
  String get ipQualitySources => '출처';

  @override
  String get ipQualityFailed => 'IP 유형을 확인할 수 없습니다';

  @override
  String get ipQualityRetry => '다시 확인';

  @override
  String get ipSourceNoType => '유형 없음';

  @override
  String get ipSourceRateLimited => '요청 제한됨';

  @override
  String get ipSourceIpMismatch => '아웃바운드 IP가 다름';

  @override
  String get hideIp => 'IP 숨기기';

  @override
  String get unsupportedByConcordCore => 'Concord 코어에서 지원하지 않음';

  @override
  String get editorUnavailable => '편집기를 사용할 수 없음';

  @override
  String get replace => '바꾸기';

  @override
  String get replaceAll => '모두 바꾸기';

  @override
  String get cameraPermissionRequired => '카메라 권한 필요';

  @override
  String get cameraPermissionDesc =>
      'QR 코드를 스캔하려면 시스템 설정에서 카메라 접근을 허용하거나, 앨범에서 QR 코드 이미지를 선택하세요.';

  @override
  String get cameraUnavailable => '카메라를 사용할 수 없음';

  @override
  String get retry => '다시 시도';

  @override
  String get invalidProfileQrcode => '이 QR 코드에는 서버 링크가 없습니다';

  @override
  String get dnsQueries => 'DNS 쿼리';

  @override
  String get recordType => '레코드 유형';

  @override
  String get answers => '응답';

  @override
  String get responseCode => '응답 코드';

  @override
  String get error => '오류';

  @override
  String get initiator => '요청자';

  @override
  String get cache => '캐시';

  @override
  String get yes => '예';

  @override
  String get no => '아니요';

  @override
  String get nonTextProviderFile => '이 외부 리소스는 텍스트 파일이 아닙니다';

  @override
  String get addCustomProxy => '프록시 추가';

  @override
  String get definitionNotMap => '구성은 이름과 유형이 있는 YAML 매핑이어야 합니다';

  @override
  String get ruleTextInvalid =>
      '규칙은 DOMAIN,example.com,DIRECT처럼 지원하는 유형으로 시작해야 합니다';

  @override
  String get ruleListInvalid =>
      '규칙은 항목마다 규칙 하나인 YAML 목록이어야 합니다. 예: - DOMAIN,example.com,DIRECT';

  @override
  String get shareLinksInvalid => '링크에서 읽을 수 있는 프록시가 없습니다';

  @override
  String shareLinkUnreadable(Object link) {
    return '읽을 수 있는 프록시가 없습니다: $link';
  }

  @override
  String proxiesProfileLabel(Object name, Object count) {
    return '$name 외 (프록시 $count개)';
  }

  @override
  String get singleShareLinkOnly =>
      '여기에는 링크를 하나만 입력하세요. 여러 개는 목록의 빠른 편집에서 편집하세요';

  @override
  String get username => '사용자 이름';

  @override
  String get emptyFallback => '빈 폴백';

  @override
  String get defaultSelected => '기본 선택';

  @override
  String get hashByInUser => '인바운드 사용자별 해시';

  @override
  String get appProxiesEmpty => '로컬 프록시 없음';

  @override
  String get nodes => '노드';

  @override
  String get localProxies => '로컬 프록시';

  @override
  String get customIssueEmptyName => '이름이 비어 있습니다';

  @override
  String customIssueReservedName(Object name) {
    return '내장 정책 이름이라 여기에서 사용할 수 없습니다: $name';
  }

  @override
  String customIssueDuplicateName(Object name) {
    return '다른 프록시 또는 프록시 그룹이 이미 사용 중인 이름입니다: $name';
  }

  @override
  String customIssueCoreRejected(Object message) {
    return '코어가 이 프록시를 해석할 수 없습니다: $message';
  }

  @override
  String customIssueMissingProxies(Object names) {
    return '존재하지 않는 프록시 또는 정책: $names';
  }

  @override
  String customIssueMissingProviders(Object names) {
    return '존재하지 않는 프록시 공급자: $names';
  }

  @override
  String get customIssueNoProxySource => '선택한 프록시나 프록시 공급자가 없어 코어가 이 그룹을 거부합니다';

  @override
  String customIssueGroupLoop(Object path) {
    return '프록시 그룹이 서로를 순환 참조합니다: $path';
  }

  @override
  String customIssueInvalidEmptyFallback(Object name) {
    return '빈 폴백은 프록시여야 하지만 존재하지 않거나 프록시 그룹입니다: $name';
  }

  @override
  String customIssueInvalidFilter(Object name, Object message) {
    return '올바른 정규식이 아닙니다($name): $message';
  }

  @override
  String customIssueMissingDialer(Object name) {
    return '존재하지 않는 다이얼러 프록시: $name';
  }

  @override
  String customIssueDialerLoop(Object proxy, Object target) {
    return '$proxy이(가) $target을(를) 거쳐 다시 $proxy(으)로 돌아오므로 다이얼이 순환합니다';
  }

  @override
  String dialerProxyLoopStopped(Object name) {
    return '$name을(를) 거치는 다이얼이 이를 사용하는 프록시로 되돌아와 연결을 중단했습니다';
  }

  @override
  String customIssuesSummary(Object count) {
    return '문제가 있는 항목 $count개, 이 프로필을 적용하면 실패할 수 있습니다';
  }

  @override
  String providerInUse(Object label, Object profiles) {
    return '$label은(는) 아직 $profiles에서 사용 중이며, 삭제하면 해당 프로필이 제대로 작동하지 않습니다. 삭제하시겠습니까?';
  }

  @override
  String proxyGroupInUse(Object label) {
    return '$label은(는) 이 프로필의 규칙, 프록시 그룹, 다이얼러 프록시, DNS 또는 NTP에서 아직 참조 중이며, 삭제하면 작동하지 않게 됩니다. 삭제하시겠습니까?';
  }

  @override
  String proxiesRemovedTip(Object removed) {
    return '다음 프록시가 삭제됩니다: $removed. 이름이 바뀐 줄은 새 프록시로 간주되며, 삭제된 프록시를 지정한 사용자 지정 프로필에는 누락으로 표시됩니다. 그래도 적용하시겠습니까?';
  }

  @override
  String proxiesReplacedTip(Object removed, Object added) {
    return '다음 프록시가 삭제됩니다: $removed. 다음 프록시가 추가됩니다: $added. 이름이 바뀐 줄은 새 프록시로 간주되며, 삭제된 프록시를 지정한 사용자 지정 프로필에는 누락으로 표시됩니다. 그래도 적용하시겠습니까?';
  }

  @override
  String get fontSize => '크기';

  @override
  String get large => '크게';

  @override
  String get extraLarge => '매우 크게';

  @override
  String get switchProfile => '프로필 전환';

  @override
  String get lastUpdated => '마지막 업데이트';

  @override
  String get filters => '필터';

  @override
  String get label => '레이블';

  @override
  String get regex => '정규식';

  @override
  String get matchCase => '대/소문자 구분';

  @override
  String get iconSets => '아이콘 세트';

  @override
  String get invalidIconSet => '올바른 아이콘 세트가 아닙니다';

  @override
  String get recommendedIcons => '추천';

  @override
  String get localImage => '로컬 이미지';

  @override
  String get iconSetsEmptyTip =>
      '아이콘 세트가 아직 없습니다. 사용자 지정 프로필 리소스 → 아이콘 세트에서 추가하세요';

  @override
  String get outbound => '아웃바운드';

  @override
  String get strictRoute => '엄격한 라우팅';

  @override
  String get congestionController => 'TCP 혼잡 제어';

  @override
  String get congestionControllerDesc => 'TCP 혼잡 제어는 mips 스택에서만 작동합니다.';

  @override
  String get routeExcludeAddress => '라우팅 제외 주소';

  @override
  String get keepAliveIdle => 'TCP 킵얼라이브 유휴 시간';

  @override
  String get disableKeepAlive => 'TCP 킵얼라이브 사용 안 함';

  @override
  String get routingMark => '라우팅 마크';

  @override
  String get strictRouteDesc => 'IPv6가 꺼져 있으면 엄격한 라우팅이 이 기기의 IPv6 연결도 차단합니다.';

  @override
  String get initFailed => '시작 실패';

  @override
  String get initFailedTip =>
      'Myntra를 시작하는 중 오류가 발생하여 계속할 수 없습니다. 세부 정보를 복사하여 문제를 보고하세요. 문제가 계속되면 데이터를 지우면 대개 앱이 다시 시작됩니다.';

  @override
  String get errorDetails => '오류 세부 정보';

  @override
  String get stackTrace => '스택 트레이스';

  @override
  String get clearDataAndExitTip =>
      '모든 프로필, 설정, 로컬 데이터를 삭제한 후 앱을 종료합니다. 앱을 다시 열면 처음부터 시작합니다.';

  @override
  String clearDataFailed(Object detail) {
    return '데이터를 지우지 못했습니다: $detail';
  }

  @override
  String get bypassPrivateRoute => '사설 주소 우회';

  @override
  String get disableIcmpForwarding => 'ICMP 전달 사용 안 함';

  @override
  String get disableIcmpForwardingDesc =>
      'ICMP 전달을 끄면 ping에 실제 지연 시간이 표시되지 않습니다.';

  @override
  String get excludeInterface => '제외할 인터페이스';

  @override
  String get includeInterface => '포함할 인터페이스';

  @override
  String get includeInterfaceDesc => '설정하면 제외할 인터페이스는 더 이상 적용되지 않습니다.';

  @override
  String get includeUid => '포함할 사용자 ID';

  @override
  String get excludeUid => '제외할 사용자 ID';

  @override
  String get excludeSrcPort => '제외할 소스 포트';

  @override
  String get excludeDstPort => '제외할 대상 포트';

  @override
  String get udpTimeout => 'UDP 시간 제한';

  @override
  String get udpTimeoutDesc =>
      'UDP 시간 제한은 초 단위이며 gvisor, system, mixed 스택에서만 작동합니다.';

  @override
  String get dnsHijackDesc => '추가하지 않으면 53번 포트로 가는 모든 DNS 쿼리를 하이재킹합니다(any:53).';

  @override
  String get tunOverrideDesc =>
      '추가한 항목은 모든 프로필을 덮어쓰며, 사용자 지정 프로필 자체 항목이 우선합니다.';

  @override
  String get generalOverrideDesc => '추가한 항목은 모든 프로필의 해당 설정을 대체합니다.';

  @override
  String get profileTunSettingsDesc =>
      '이 프로필에만 적용되며 네트워크 설정의 TUN 덮어쓰기보다 우선합니다.';

  @override
  String settingsCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '설정 $count개',
    );
    return '$_temp0';
  }

  @override
  String sectionsInEffect(Object count) {
    return '$count개 적용 중';
  }

  @override
  String itemsCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '항목 $count개',
    );
    return '$_temp0';
  }

  @override
  String get additionalPrefix => '이름 접두사';

  @override
  String get additionalSuffix => '이름 접미사';

  @override
  String get skipCertVerify => '인증서 검증 건너뛰기';

  @override
  String get ipVersion => 'IP 버전';

  @override
  String get addFilters => '필터 추가';

  @override
  String failedItem(Object label, Object message) {
    return '$label: $message';
  }

  @override
  String failedCount(Object count) {
    return '$count개 항목 실패. 눌러서 보기';
  }

  @override
  String get importConfigInvalid => '가져올 수 있는 구성 파일이 아닙니다';

  @override
  String get profileContentEmpty => '구독 내용이 비어 있습니다';

  @override
  String get profileContentWebPage => '구독이 아니라 웹페이지를 받았습니다. 링크를 확인하세요';

  @override
  String get importConfigReplaceTip => '가져오면 이 프로필의 현재 프록시 그룹, 규칙, 설정이 대체됩니다';

  @override
  String get hostname => '호스트 이름';

  @override
  String get cipher => '암호화 방식';

  @override
  String get protocol => '프로토콜';

  @override
  String get protocolParam => '프로토콜 매개변수';

  @override
  String get obfs => '난독화';

  @override
  String get obfsParam => '난독화 매개변수';

  @override
  String get obfsPassword => '난독화 비밀번호';

  @override
  String get obfsMode => '난독화 모드';

  @override
  String get obfsHost => '난독화 호스트';

  @override
  String get plugin => '플러그인';

  @override
  String get pluginMode => '플러그인 모드';

  @override
  String get pluginHost => '플러그인 호스트';

  @override
  String get pluginPath => '플러그인 경로';

  @override
  String get pluginUsername => '플러그인 사용자 이름';

  @override
  String get pluginPassword => '플러그인 비밀번호';

  @override
  String get pluginCipher => '플러그인 암호화 방식';

  @override
  String get privateKey => '개인 키';

  @override
  String get publicKey => '공개 키';

  @override
  String get privateKeyPassphrase => '개인 키 암호';

  @override
  String get preSharedKey => '사전 공유 키';

  @override
  String get secretKey => '키';

  @override
  String get transport => '전송';

  @override
  String get uploadBandwidth => '업로드 대역폭';

  @override
  String get downloadBandwidth => '다운로드 대역폭';

  @override
  String get protocolVersion => '프로토콜 버전';

  @override
  String get portHopping => '포트 호핑';

  @override
  String get hopInterval => '호핑 간격';

  @override
  String get congestionControl => '혼잡 제어';

  @override
  String get udpRelayMode => 'UDP 릴레이 모드';

  @override
  String get allowedIps => '허용 IP';

  @override
  String get remoteDnsResolve => '원격 DNS 확인';

  @override
  String get clientFingerprint => '클라이언트 핑거프린트';

  @override
  String get requestHeaders => '요청 헤더';

  @override
  String transportHeaders(Object transport) {
    return '$transport 요청 헤더';
  }

  @override
  String get required => '필수';

  @override
  String get ageSecretKey => 'age 비밀 키';

  @override
  String get ageEncryptedProfile => '암호화된 프로필';

  @override
  String get ageSecretKeyRequiredTip =>
      '이 프로필은 age로 암호화되어 있어 복호화하려면 age 비밀 키가 필요합니다';

  @override
  String get currentOutboundDesc => '시작 버튼이 있어 제거할 수 없습니다';

  @override
  String get running => '실행 중';

  @override
  String get root => 'Root';

  @override
  String get notRunning => '실행 중 아님';

  @override
  String trafficPeak(Object value) {
    return '최고 $value';
  }

  @override
  String trafficTotal(Object value) {
    return '합계 $value';
  }

  @override
  String get ipQualityShort => '품질';

  @override
  String get ipTypeUnknown => '알 수 없는 유형';

  @override
  String get tapIconToRetry => '아이콘을 눌러 다시 시도';

  @override
  String get networkTakeover => '트래픽 가로채기';

  @override
  String portValue(Object port) {
    return '포트 $port';
  }

  @override
  String serviceAbnormalCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '문제 $count건',
    );
    return '$_temp0';
  }

  @override
  String get serviceAllAvailable => '모두 사용 가능';

  @override
  String get serviceShownOnDashboard => '대시보드에 표시됨';

  @override
  String groupTimeoutCount(Object count) {
    return '$count개 시간 초과';
  }

  @override
  String get groupCountUnit => '개';

  @override
  String groupCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '그룹 $count개',
    );
    return '$_temp0';
  }

  @override
  String get proxyGroupsAfterStart => '코어가 시작되면 그룹이 여기에 표시됩니다';

  @override
  String get usedShort => '사용';

  @override
  String profileUpdatedAt(Object time) {
    return '$time 업데이트';
  }

  @override
  String profileExpiresIn(Object date, num days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days일',
    );
    return '$date 만료, $_temp0 남음';
  }

  @override
  String profileDaysLeft(num days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days일 남음',
    );
    return '$_temp0';
  }

  @override
  String get target => '대상';

  @override
  String get outboundExit => '출구';

  @override
  String get duration => '소요 시간';

  @override
  String get traffic => '트래픽';

  @override
  String get totalDownload => '다운로드량';

  @override
  String get totalUpload => '업로드량';

  @override
  String get initiatorShort => '출처';

  @override
  String get result => '결과';

  @override
  String get elapsed => '소요';

  @override
  String get connectionStats => '연결 통계';

  @override
  String get connectionStatsDesc => '실시간 연결, 최근 요청, DNS 쿼리';

  @override
  String get memoryInfoDesc => '앱과 코어가 사용하는 메모리';

  @override
  String get editDashboard => '대시보드 편집';

  @override
  String get done => '완료';

  @override
  String get dashboardAddableSection => '추가 가능';

  @override
  String customImportDroppedSubRules(num count, Object label) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '사용자 지정 프로필은 하위 규칙을 지원하지 않아 SUB-RULE 규칙 $label개를 제외했습니다',
    );
    return '$_temp0';
  }

  @override
  String get autoInclude => '자동 포함';

  @override
  String get allReferencedProxies => '참조된 모든 프록시';

  @override
  String get allReferencedProxyProviders => '참조된 모든 프록시 공급자';

  @override
  String get clearDnsCache => 'DNS 캐시 지우기';

  @override
  String get dnsCacheCleared => 'DNS 캐시를 지웠습니다';

  @override
  String get clearDnsCacheFailed => 'DNS 캐시를 지우지 못했습니다';

  @override
  String get select => '선택';

  @override
  String get preferred => '우선';

  @override
  String get addToLocalProxies => '로컬 프록시에 추가';

  @override
  String addedToLocalProxies(Object name) {
    return '$name을(를) 로컬 프록시에 추가했습니다';
  }

  @override
  String alreadyInLocalProxies(Object name) {
    return '$name은(는) 이미 로컬 프록시에 있습니다';
  }

  @override
  String get mitm => 'MITM';

  @override
  String get httpsDecryption => 'HTTPS 복호화';

  @override
  String get httpCapture => 'HTTP 캡처';

  @override
  String get httpCaptureNoHosts => '호스트 이름에 호스트를 추가할 때까지 아무것도 기록되지 않습니다.';

  @override
  String get httpCaptureLimit => '최대 기록 수';

  @override
  String get httpCaptureMemoryOnly => '메모리에만 보관';

  @override
  String get httpRequests => 'HTTP 요청';

  @override
  String httpRequestCount(int count) {
    return 'HTTP 요청 $count개';
  }

  @override
  String latestHttpRequest(String request) {
    return '최근 $request';
  }

  @override
  String get httpRequestsMissing => '캡처를 켜기 전에 보냈거나 이미 지워진 요청은 표시되지 않습니다.';

  @override
  String get noHttpRequests => '아직 요청이 없습니다';

  @override
  String get noHttpRequestsHint => '이 연결은 복호화되었으며, 그 위의 HTTP 요청이 여기에 표시됩니다';

  @override
  String get httpRequestCleared => '이 요청의 기록은 지워졌습니다';

  @override
  String get httpCaptureOff => '캡처가 꺼져 있습니다';

  @override
  String get inProgress => '진행 중';

  @override
  String get method => '메서드';

  @override
  String get originalUrl => '원래 URL';

  @override
  String get httpTiming => '소요 시간';

  @override
  String get httpWaiting => '응답 대기';

  @override
  String get httpReceiving => '수신';

  @override
  String get requestBody => '요청 본문';

  @override
  String get response => '응답';

  @override
  String get responseBody => '응답 본문';

  @override
  String get responseHeaders => '응답 헤더';

  @override
  String get matchedRules => '일치한 규칙';

  @override
  String get overview => '개요';

  @override
  String get viewAll => '모두 보기';

  @override
  String get copyAsBase64 => 'Base64로 복사';

  @override
  String get copyAsCurl => 'cURL로 복사';

  @override
  String get closeConnection => '연결 닫기';

  @override
  String get copyHost => '호스트 복사';

  @override
  String get copyDestination => '대상 주소 복사';

  @override
  String get copyRequest => '요청 복사';

  @override
  String get copyResponse => '응답 복사';

  @override
  String get copyResponseBody => '응답 본문 복사';

  @override
  String get httpBodyProtobufGuess =>
      '스키마 없이 Protobuf로 읽었습니다. 필드 번호만 표시되며 유형은 추정입니다.';

  @override
  String get exportHar => 'HAR 내보내기';

  @override
  String get mitmAddRejectRule => '거부 규칙 추가';

  @override
  String get mitmAddMapLocalRule => '로컬 매핑 규칙 추가';

  @override
  String get httpExportPrivateTitle => '개인 정보 포함';

  @override
  String get httpExportPrivate =>
      '요청에는 쿠키, 토큰, 비밀번호, 양식 내용이 담길 수 있습니다. 공유할 내용과 대상을 확인하세요.';

  @override
  String get mitmRuleCopiedForStash =>
      '이 모듈은 Stash 오버라이드이므로 규칙을 복사했습니다. 직접 추가하세요.';

  @override
  String get binaryData => '바이너리 데이터';

  @override
  String get httpBodyNotKept => '메모리가 부족해 기록되지 않았습니다.';

  @override
  String get httpBodyTruncated => '이 본문은 앞부분만 기록되었습니다.';

  @override
  String httpBodyUndecoded(Object encoding) {
    return '$encoding을(를) 디코딩할 수 없어 전송된 그대로의 데이터를 표시합니다.';
  }

  @override
  String get mitmEnableTip =>
      '켜면 Myntra가 복호화되는 호스트로 보내는 모든 내용을 읽을 수 있습니다(쿠키와 비밀번호 포함). 재작성이 필요한 호스트에만 켜세요.';

  @override
  String get generateCertificate => '인증서 생성';

  @override
  String get regenerateCertificate => '인증서 다시 생성';

  @override
  String get regenerateCertificateTip =>
      '새 인증서가 현재 인증서를 대체하며, Myntra는 가능한 경우 현재 인증서를 이 기기의 신뢰할 수 있는 루트에서 제거합니다. 현재 인증서를 신뢰하는 다른 모든 기기에는 새 인증서를 설치해야 합니다.';

  @override
  String get exportCertificate => '인증서 내보내기';

  @override
  String get installCertificate => '시스템에 설치';

  @override
  String get installCertificateSuccess => '인증서를 설치했습니다';

  @override
  String validUntil(Object date) {
    return '$date까지 유효';
  }

  @override
  String get mitmCertificateExportTip => '내보낸 뒤 복호화할 기기에서 신뢰하도록 설정하세요.';

  @override
  String get mitmTrustReady => '신뢰됨';

  @override
  String get mitmTrustUntrusted => '완전히 신뢰되지 않음';

  @override
  String get mitmTrustNotInstalled => '설치되지 않음';

  @override
  String get mitmTrustChecking => '확인 중…';

  @override
  String get mitmCertificateAndroidReadyTip =>
      '사용자 인증서를 신뢰하는 앱(주로 브라우저)만 복호화됩니다.';

  @override
  String get mitmAndroidRootDesc => '루팅하지 않으면 사용자 인증서를 신뢰하는 앱만 복호화됩니다.';

  @override
  String get mitmCertificateLinuxTip => 'Flatpak 브라우저에는 내보낸 인증서를 직접 가져와야 합니다.';

  @override
  String mitmCertutilMissing(Object command) {
    return 'Chrome과 Firefox는 자체 인증서 저장소를 쓰며, 여기에는 certutil이 필요합니다: $command';
  }

  @override
  String mitmMissingStores(Object stores) {
    return '아직 추가되지 않음: $stores';
  }

  @override
  String get httpRequestsReadFailed => '요청을 읽을 수 없습니다';

  @override
  String get requestBodyReadFailed => '요청 본문을 읽을 수 없습니다';

  @override
  String get responseBodyReadFailed => '응답 본문을 읽을 수 없습니다';

  @override
  String mitmGrpcOverLimit(Object size) {
    return '압축을 풀면 $size MB를 넘어 압축된 데이터를 표시합니다';
  }

  @override
  String mitmUntrustedStores(Object stores) {
    return '설치됐지만 신뢰하지 않음: $stores';
  }

  @override
  String get mitmSystemStoreFailed => '인증서를 시스템의 신뢰할 수 있는 루트에 추가하지 못했습니다';

  @override
  String get mitmRootUntilReboot =>
      '인증서를 유지할 Magisk, KernelSU, APatch를 찾지 못했습니다. 기기를 다시 시작한 후 다시 설치하세요.';

  @override
  String get mitmRootPendingReboot => '인증서는 기기를 다시 시작한 후 적용됩니다.';

  @override
  String get mitmInstallSystemCaTip =>
      'root가 감지되어 인증서가 Magisk, KernelSU 또는 APatch 모듈 \"FlClash MITM CA\"로 시스템 신뢰 인증서에 추가됩니다. 이후 이 기기의 모든 앱이 이를 신뢰하며, 개인 키를 가진 사람은 이 기기의 HTTPS 트래픽을 복호화할 수 있습니다. 되돌리려면 인증서를 다시 생성하거나 root 관리자에서 모듈을 제거한 뒤 다시 시작하세요. root가 거부되면 사용자 인증서로 설치합니다.';

  @override
  String get mitmInstallUserCaTip =>
      'root가 감지되지 않아 사용자 인증서로만 설치할 수 있습니다. 사용자 인증서를 신뢰하는 앱(주로 브라우저)만 복호화되고 다른 앱은 나열한 호스트에 연결하지 못하므로 해당 호스트는 나열하지 마세요. Android 11부터는 시스템 설정에서 직접 설치를 마쳐야 합니다.';

  @override
  String mitmCertificateSavedTip(Object fileName) {
    return '$fileName을(를) 다운로드에 저장했습니다. 설정의 \'보안 › 암호화 및 사용자 인증 정보 › 인증서 설치 › CA 인증서\'에서 설치하세요.';
  }

  @override
  String get openSettings => '설정 열기';

  @override
  String mitmRemoveOldCertificateTip(Object name) {
    return '설정의 \'보안 › 암호화 및 사용자 인증 정보 › 신뢰할 수 있는 자격증명 › 사용자\'에서 이전 인증서 $name을(를) 제거한 뒤 새 인증서를 설치하세요.';
  }

  @override
  String mitmOldCertificateLeftTip(Object name) {
    return '이전 인증서 $name을(를) 제거하지 못했습니다. 신뢰할 수 있는 루트에서 직접 제거하세요.';
  }

  @override
  String mitmOldSystemCertificateLeftTip(Object name) {
    return '이전 인증서 $name이(가) 시스템의 신뢰할 수 있는 인증서에 남아 있습니다. 루트 관리자에서 Myntra의 루트 권한을 허용한 뒤 다시 생성하거나, 그곳에서 \'FlClash MITM CA\' 모듈을 제거하고 다시 시작하세요.';
  }

  @override
  String get removeCertificate => '인증서 제거';

  @override
  String get removeCertificateSuccess => '인증서를 제거했습니다';

  @override
  String get mitmSystemStoreRemoveFailed =>
      '인증서를 시스템의 신뢰할 수 있는 루트에서 제거하지 못했습니다';

  @override
  String get mitmRemoveInSettings => '설정에서 제거';

  @override
  String mitmRemoveUserCertificateTip(Object name) {
    return 'Android에서는 앱이 사용자 인증서를 제거할 수 없습니다. 설정의 \'보안 › 암호화 및 사용자 인증 정보 › 신뢰할 수 있는 자격증명 › 사용자\'에서 $name을(를) 제거하세요.';
  }

  @override
  String get mitmCannotRemove => '제거할 수 없음';

  @override
  String get mitmRemoveSystemCertificateTip =>
      '인증서는 루트 모듈 \'FlClash MITM CA\'가 시스템에 추가했습니다. 루트 관리자에서 Myntra의 루트 권한을 허용한 뒤 다시 시도하거나, 그곳에서 모듈을 제거하고 다시 시작하세요.';

  @override
  String get mitmDecryptHost => '이 호스트 복호화';

  @override
  String mitmDecryptHostTip(Object host) {
    return '$host을(를) 호스트 이름 목록에 추가할까요? Myntra가 쿠키와 비밀번호를 포함해 이 호스트로 보내는 내용을 읽을 수 있습니다.';
  }

  @override
  String get mitmClientRefusedCertificate =>
      '클라이언트가 인증서를 거부했습니다. 인증서를 설치하거나, 앱이 인증서를 고정한 경우 이 호스트를 제외하세요.';

  @override
  String get mitmExcludeHost => '복호화에서 제외';

  @override
  String mitmExcludeHostTip(Object host) {
    return '호스트 이름 목록 맨 위에 -$host을(를) 추가할까요? 이후 이 호스트는 복호화되지 않습니다.';
  }

  @override
  String get urlRewrite => 'URL 재작성';

  @override
  String get headerRewrite => '헤더 재작성';

  @override
  String get bodyRewrite => '본문 재작성';

  @override
  String get mapLocal => '로컬 매핑';

  @override
  String get requestBodyMock => '요청 본문 대체';

  @override
  String get clientSourceAddress => '클라이언트 주소';

  @override
  String get skipVerifyHostname => '인증서를 검증하지 않는 호스트';

  @override
  String get mitmModules => '모듈';

  @override
  String get mitmModule => '모듈';

  @override
  String get mitmModuleInvalid =>
      'Surge 모듈, Loon 플러그인, Quantumult X 스니펫, Stash 오버라이드가 아닙니다';

  @override
  String get arguments => '인수';

  @override
  String get mitmRoutingRules => '라우팅 규칙';

  @override
  String get mitmIgnoredLines => '무시된 줄';

  @override
  String get mitmModuleRulesDesc => '프로필 자체 규칙보다 먼저 적용됩니다.';

  @override
  String get mitmRequestRulesDesc =>
      'URL-REGEX 및 USER-AGENT 규칙은 URL 재작성으로 동작하며, HTTPS는 목록의 호스트에만 적용됩니다.';

  @override
  String mitmModuleSystemTip(Object system) {
    return '$system용으로 작성되었습니다. 일부 줄은 이 기기의 앱과 맞지 않을 수 있습니다.';
  }

  @override
  String mitmModuleRequirementTip(Object requirement) {
    return '이 모듈은 $requirement을(를) 요구하지만 이 기기는 충족하지 않아 의도대로 작동하지 않을 수 있습니다.';
  }

  @override
  String mitmExitModules(Object modules) {
    return '모듈: $modules';
  }

  @override
  String get mitmModuleRiskTitle => '이 모듈을 켤까요?';

  @override
  String get mitmNetworkRisk => '켜져 있는 동안 아래 네트워크 설정을 덮어씁니다.';

  @override
  String mitmSkipVerifyRisk(Object hosts) {
    return '켜면 다음 호스트의 서버 인증서를 더 이상 검증하지 않아, 이들을 사칭하는 서버를 알아차릴 수 없습니다: $hosts';
  }

  @override
  String mitmClientSourceRisk(Object addresses) {
    return '다음 클라이언트의 트래픽만 복호화합니다: $addresses. TUN이 켜져 있으면 이 기기의 앱은 TUN 주소에서 연결하므로 제외될 수 있습니다.';
  }

  @override
  String get mitmClientSourceTunTip =>
      'TUN이 켜져 있으면 이 기기의 앱을 복호화하려면 TUN 주소를 포함하세요.';

  @override
  String get mitmNetworkChanges => '네트워크 설정';

  @override
  String mitmChangeReplace(Object values) {
    return '$values(으)로 바꿈';
  }

  @override
  String mitmChangeInsert(Object values) {
    return '앞에 $values 추가';
  }

  @override
  String mitmChangeAppend(Object values) {
    return '$values 추가';
  }

  @override
  String get mitmChangeOverridesYours => '내 설정보다 우선 적용됨';

  @override
  String mitmChangeReplacedBy(Object module) {
    return '모듈 $module이(가) 우선 적용됨';
  }

  @override
  String mitmSkipSection(Object section) {
    return '[$section] 섹션은 지원되지 않습니다';
  }

  @override
  String get mitmSkipSetting => '이 설정은 지원되지 않습니다';

  @override
  String get mitmSkipScriptType => '이 유형의 스크립트는 지원되지 않습니다';

  @override
  String get mitmSkipRule => '이 규칙 유형은 지원되지 않습니다';

  @override
  String get mitmSkipHttpRulePolicy =>
      'URL-REGEX 및 USER-AGENT 규칙은 REJECT 계열 정책만 사용할 수 있습니다';

  @override
  String get mitmSkipFinalRule => '모듈 규칙은 맨 앞에 들어가므로 최종 규칙은 그 뒤의 모든 규칙을 가립니다';

  @override
  String get mitmSkipDeviceRule =>
      '이 규칙에는 Myntra가 읽을 수 없는 기기 또는 네트워크 정보가 필요합니다';

  @override
  String get mitmSkipRequirement => '이 기기는 이 줄의 사용 조건을 충족하지 않습니다';

  @override
  String get mitmSkipManagedCa => 'CA 인증서는 Myntra가 관리하며 모듈이 변경할 수 없습니다';

  @override
  String get mitmSkipProxies => '모듈은 프록시와 프록시 그룹을 변경할 수 없습니다';

  @override
  String get mitmSkipAppOnly => '원래 앱에만 있는 기능으로, Myntra에는 대응하는 항목이 없습니다';

  @override
  String get mitmSkipReflect => 'Myntra는 패킷을 보낸 쪽으로 되돌려 보낼 수 없습니다';

  @override
  String get mitmSkipConditional => '조건부 재작성은 지원되지 않습니다';

  @override
  String get mitmSkipSkipVerifyAll => '모든 호스트에 대해 인증서 검증을 끌 수는 없습니다';

  @override
  String get mitmSkipRelativeData =>
      '이 줄이 가리키는 파일이 첨부되어 있지 않습니다. URL을 쓰거나 첨부하세요';

  @override
  String get mitmSkipNotDownloaded => '파일이 아직 다운로드되지 않았습니다';

  @override
  String get mitmSkipUnreadable => '이 줄을 읽을 수 없습니다';

  @override
  String get mitmAddLocalFile => '로컬 파일 추가';

  @override
  String get mitmNewModule => '새 모듈';

  @override
  String get mitmAttachments => '첨부 파일';

  @override
  String get mitmAttachmentsDesc =>
      '각 줄은 script-path=a.js처럼 파일 이름으로 첨부 파일을 참조합니다.';

  @override
  String mitmFileTooLarge(Object size) {
    return '파일이 ${size}MB보다 큽니다';
  }

  @override
  String get mitmSkipDisabled => '인수로 꺼져 있습니다';

  @override
  String get mitmSkipEvent => '이 이벤트는 지원되지 않습니다';

  @override
  String get mitmRunScript => '지금 실행';

  @override
  String get mitmScriptCron => '예약';

  @override
  String get mitmScriptEvent => '이벤트';

  @override
  String get mitmScriptGeneric => '일반';

  @override
  String get mitmExcluded => '제외';

  @override
  String get mitmScriptNoOutput => '스크립트가 출력 없이 끝났습니다';

  @override
  String get mitmScriptRiskTitle => '이 모듈의 스크립트를 실행할까요?';

  @override
  String get mitmModulesTurnedOff => '모듈이 꺼졌습니다';

  @override
  String mitmModuleTurnedOffDesc(Object name) {
    return '$name 업데이트에 아직 동의하지 않은 스크립트나 네트워크 변경이 포함되어 있습니다';
  }

  @override
  String mitmModulesTurnedOffDesc(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '모듈 $count개의 업데이트에 아직 동의하지 않은 스크립트나 네트워크 변경이 포함되어 있습니다',
    );
    return '$_temp0';
  }

  @override
  String get mitmScriptRisk =>
      '스크립트가 일치하는 호스트의 트래픽을 읽고 바꿀 수 있으며, 쿠키와 토큰도 포함되고 직접 요청을 보낼 수도 있습니다. 출처를 신뢰할 때만 켜세요. 켜면 이후 업데이트는 다시 묻지 않고 적용됩니다.';

  @override
  String get mitmModuleUnreadableRisk =>
      '모듈 파일을 읽을 수 없어 무엇을 바꾸는지 알 수 없습니다. 출처를 신뢰할 때만 켜세요.';

  @override
  String get skipServerCertVerify => '서버 인증서 검증 건너뛰기';

  @override
  String get blockQuic => 'QUIC 차단';

  @override
  String get http2 => 'HTTP/2';

  @override
  String get decryptUntrusted => '로컬 신뢰 없이 복호화';

  @override
  String invalidOfCount(Object invalid, Object total) {
    return '$total개 중 $invalid개 무효';
  }

  @override
  String get batchLineInputTip => '한 줄에 한 항목';

  @override
  String get downloadingUpdate => '업데이트 다운로드 중';

  @override
  String get updateFailed => '업데이트 실패';

  @override
  String get updateDownloadTest => '업데이트 다운로드 테스트';

  @override
  String get liveStatusTest => '실시간 상태 카드 테스트';

  @override
  String get updateDownloadStarted => '업데이트 다운로드를 시작했습니다. 진행 상황은 대시보드에서 확인하세요.';

  @override
  String get updateReady => '업데이트 준비 완료';

  @override
  String get updateReadyTip => '업데이트를 다운로드했습니다. 눌러서 설치하세요.';

  @override
  String get stopUpdateDownloadTip => '업데이트 다운로드를 중지할까요?';

  @override
  String get forceRestartCoreAsk => '코어를 강제로 다시 시작할까요?';

  @override
  String get forceRestartCoreAskDesc => '진행 중인 연결이 끊어집니다';

  @override
  String get stopUpdateDownloadDesc => '이미 받은 부분은 삭제됩니다';

  @override
  String get stopDownload => '중지';

  @override
  String get updateInstallFailed =>
      '업데이트를 설치할 수 없습니다. 릴리스 페이지에서 직접 다운로드할 수 있습니다.';

  @override
  String get updateNotVerified => '다운로드한 업데이트를 확인할 수 없습니다.';

  @override
  String get updateRestartTip => '업데이트를 설치하기 위해 Myntra가 종료되며, 완료되면 다시 열립니다.';

  @override
  String get updateDownloadFailed => '업데이트를 다운로드할 수 없습니다.';

  @override
  String get updateFileMissing => '릴리스에 업데이트 파일이 없습니다. 릴리스 페이지에서 직접 다운로드하세요.';

  @override
  String updateRestartCountdown(Object version) {
    return '$version 준비가 끝났습니다. 몇 초 후 Myntra가 다시 시작되며 업데이트를 설치합니다. 탭하면 종료할 때까지 기다립니다.';
  }

  @override
  String get updateOnExitTip => '업데이트는 Myntra를 종료할 때 설치됩니다.';

  @override
  String get rollback => '롤백';

  @override
  String rollbackTo(Object version) {
    return '$version(으)로 롤백';
  }

  @override
  String rollbackConfirm(Object version) {
    return 'Myntra를 닫고 $version(으)로 되돌린 뒤 다시 엽니다. 더 새로운 버전이 나올 때까지 자동 업데이트는 지금 버전을 건너뜁니다.';
  }

  @override
  String get rollbackFailed => '이전 버전으로 롤백하지 못했습니다.';

  @override
  String get defaultNameserverDesc =>
      '다른 DNS 서버의 도메인을 확인합니다. IP 주소만 입력할 수 있습니다.';

  @override
  String get nameserverDesc =>
      '기본으로 사용하는 DNS 서버입니다. 예: 223.5.5.5, tls://1.1.1.1, https://dns.google/dns-query';

  @override
  String get fallbackDesc => '폴백 필터가 Nameserver 결과를 오염으로 판단하면 이 서버의 결과를 사용합니다.';

  @override
  String get proxyServerNameserverDesc => '프록시 서버의 도메인 확인에만 사용합니다.';

  @override
  String get proxyServerNameserverPolicyDesc =>
      '일치하는 프록시 서버 도메인은 Proxy Server Nameserver 대신 여기서 지정한 DNS 서버를 사용합니다.';

  @override
  String get directNameserverDesc => '직접 연결의 도메인을 확인합니다.';

  @override
  String get nameserverPolicyDesc =>
      '일치하는 도메인은 Nameserver와 Fallback 대신 여기서 지정한 DNS 서버를 사용합니다.';

  @override
  String get fakeipFilterDesc =>
      '이 도메인에는 Fake-IP 대신 실제 IP를 반환합니다. whitelist 모드에서는 이 도메인만 Fake-IP를 사용합니다.';

  @override
  String get fallbackFilterGeositeDesc =>
      '이 GeoSite 분류의 도메인은 바로 Fallback으로 확인합니다.';

  @override
  String get fallbackFilterIpcidrDesc =>
      'Nameserver가 이 범위의 IP를 반환하면 Fallback 결과를 사용합니다.';

  @override
  String get fallbackFilterDomainDesc => '이 도메인은 바로 Fallback으로 확인합니다.';

  @override
  String get liveStatus => '실시간 상태';

  @override
  String get coreStopped => '코어가 중지됨';

  @override
  String get coreStoppedDesc => '앱과 코어의 연결이 끊어졌습니다';

  @override
  String coreStoppedWithReason(Object reason) {
    return '앱과 코어의 연결이 끊어졌습니다: $reason';
  }

  @override
  String mixedPortReset(Object value, Object port) {
    return '혼합 포트는 $value일 수 없어 $port(으)로 되돌렸습니다';
  }

  @override
  String get restartCore => '코어 다시 시작';

  @override
  String get installUpdate => '업데이트 설치';

  @override
  String liveStatusPosition(Object index, Object count) {
    return '$count개 중 $index번째';
  }

  @override
  String get coreStarting => '코어 시작 중';

  @override
  String get coreStartingDesc => '코어에 연결하는 중';

  @override
  String get coreRunning => '코어 실행 중';

  @override
  String get coreRunningDesc => '앱이 코어에 연결되어 있습니다';

  @override
  String get forceRestartCore => '강제 다시 시작';

  @override
  String get vpnPermissionNotGranted =>
      'VPN 권한이 허용되지 않아 VPN을 시작하지 않았습니다. 다른 앱이 상시 사용 VPN으로 설정되어 있어도 시작할 수 없습니다.';

  @override
  String get vpnServiceStartFailed => 'VPN 서비스를 시작하지 못했습니다.';

  @override
  String get requestPath => '경로';

  @override
  String get statusCode => '상태 코드';

  @override
  String get contentKind => '유형';

  @override
  String get httpRewritten => '재작성됨';

  @override
  String get httpAnswerReject => '거부됨';

  @override
  String get httpAnswerRedirect => '리디렉션';

  @override
  String get httpAnswerScript => '스크립트 응답';

  @override
  String get httpBodyText => '텍스트';

  @override
  String get httpBodyImage => '이미지';

  @override
  String get regexReplace => '정규식 치환';

  @override
  String get owningConnection => '소속 연결';

  @override
  String get selectHttpRequest => '요청을 선택하세요';

  @override
  String get selectHttpRequestHint => '요청, 응답, 소요 시간이 여기에 표시됩니다';

  @override
  String httpConditionShows(String count) {
    return '요청 $count개로 좁혀집니다';
  }

  @override
  String httpConditionValuesIn(String field) {
    return '현재 요청의 $field';
  }

  @override
  String get httpConditionTip =>
      '같은 필드의 조건은 하나만 맞으면 되고, 다른 필드의 조건은 모두 맞아야 합니다.';

  @override
  String get guardProtected => '보호 중';

  @override
  String get guardBlocked => '모든 트래픽 차단됨';

  @override
  String get guardExposed => '보호 실패';

  @override
  String get guardOff => '연결 안 됨';

  @override
  String get protection => '보호';

  @override
  String get routing => '라우팅';

  @override
  String get routingGlobal => '전역';

  @override
  String get routingChinaDirect => '중국 직결';

  @override
  String get routerMode => '라우터 모드';

  @override
  String get routerModeDesc =>
      '이번 세션에서 Myntra의 로컬 프록시를 일시 중지합니다. 외부 라우터가 기본 게이트웨이인지 확인하세요.';

  @override
  String get routerModeConfirm =>
      '먼저 이 네트워크의 기본 게이트웨이가 외부 라우터인지 확인하세요. Myntra가 로컬 프록시 연결을 끊으면 트래픽은 시스템 네트워크 설정을 따릅니다. Myntra는 실제 경로를 확인할 수 없습니다. 특히 네트워크를 바꾸면 실제 IP가 노출될 수 있습니다.\n\n연결하거나 Myntra를 종료하면 이 모드가 끝납니다. 스위치를 꺼도 연결은 끊긴 상태로 유지됩니다.';

  @override
  String get routerModeActive =>
      '로컬 프록시가 일시 중지되었습니다. 기본 게이트웨이를 확인하세요. ‘연결’을 누르면 Myntra가 다시 시작됩니다.';

  @override
  String get routerModeUnavailable =>
      '라우터 모드를 사용할 수 없습니다. 연결 및 보호 상태를 확인하세요. 엄격 모드와 보호 일시 중지가 모두 꺼져 있어야 합니다.';

  @override
  String get routerModeFailed =>
      'Myntra 연결이 끊겼고 네트워크가 차단되지 않았는지 확인할 수 없습니다. 연결 및 보호 상태를 확인하세요.';

  @override
  String get noServers => '아직 서버가 없습니다.';

  @override
  String get noSupportedNodes => '이 구독의 노드는 모두 지원되지 않습니다';

  @override
  String skippedNodes(int count) {
    return '지원되지 않는 노드 $count개를 건너뛰었습니다';
  }

  @override
  String get mintyxDeploy => 'Mintyx로 배포';

  @override
  String get mintyxDeployHint =>
      '아직 서버가 없나요? Mintyx로 내 VPS에 한 번에 배포하면 끝나는 대로 여기에 자동으로 추가됩니다. 배포하는 동안 Myntra를 종료하지 마세요. 배포 프로그램이 이 컴퓨터에 서버를 바로 추가합니다.';

  @override
  String get guardProtectedDesc => '트래픽은 터널을 통해서만 나갈 수 있습니다.';

  @override
  String get guardBlockedDesc => '터널이 준비되지 않아 모든 트래픽을 막고 있습니다.';

  @override
  String get serverGone => '사용하던 서버가 구독에서 사라져 트래픽을 막고 있습니다. 다른 서버를 고르세요.';

  @override
  String get guardExposedDesc =>
      '킬 스위치가 작동하지 않습니다. 트래픽이 터널을 우회할 수 있습니다. 프로그램이 실제 IP를 알 수 있습니다.';

  @override
  String get localProxyUnprotectedDesc =>
      '여기서는 킬 스위치가 없습니다. 이 프록시를 쓰도록 설정한 프로그램만 서버를 거치고, 나머지는 직접 연결되어 실제 IP가 드러납니다.';

  @override
  String get guardOffDesc => '연결하면 모든 트래픽은 터널을 통해서만 나갑니다.';

  @override
  String get guardOffUnprotectedDesc =>
      'Myntra가 트래픽을 맡고 있지 않아 트래픽이 터널을 거치지 않고 바로 나갈 수 있습니다. 연결하면 보호를 다시 시작합니다. 직접 연결하려면 보호를 일시 중지하세요.';

  @override
  String get pauseProtection => '보호 일시 중지';

  @override
  String get pauseProtectionTitle => '보호를 일시 중지할까요?';

  @override
  String get pauseProtectionDesc =>
      '일시 중지 중에는 Myntra가 아무것도 차단하지 않으며 부팅할 때도 차단하지 않습니다. 트래픽이 바로 나가고 실제 IP가 보입니다. 스위치를 끄거나 연결하면 다시 보호합니다. 일시 중지하지 않으면 부팅 후 Myntra가 넘겨받을 때까지 LAN 허용 목록의 기기에만 연결할 수 있습니다.';

  @override
  String get pauseProtectionConfirm =>
      'Myntra가 연결을 끊고 부팅 시 차단을 포함한 모든 차단을 해제합니다. 이후 모든 트래픽이 로컬 네트워크로 바로 나가며 실제 IP가 노출될 수 있습니다.';

  @override
  String get pauseProtectionFailed =>
      '차단을 해제하지 못했습니다. 다시 시도하고, 그래도 안 되면 Myntra를 다시 설치한 뒤 일시 중지하세요.';

  @override
  String get exitConfirmTitle => 'Myntra를 종료할까요?';

  @override
  String get exitConfirmMessage =>
      '종료하면 다음에 컴퓨터를 다시 시작할 때까지 트래픽이 프록시를 거치지 않고 바로 나가며 실제 IP가 노출될 수 있습니다. 계속 보호받으려면 Myntra를 실행해 두세요.';

  @override
  String get pauseProtectionAdminPrompt => '보호를 일시 중지하려면 관리자 암호가 필요합니다.';

  @override
  String get pauseProtectionNeedsAdmin => '관리자 승인을 받지 못해 보호가 계속 켜져 있습니다.';

  @override
  String get strictMode => '엄격 모드';

  @override
  String get strictModeDesc =>
      '엄격 모드에서는 Myntra가 연결되어 있지 않은 동안 인터넷이 완전히 차단되며, 트래픽 허용이나 모드 끄기는 관리자만 할 수 있습니다.';

  @override
  String get strictModeTitle => '엄격 모드를 켤까요?';

  @override
  String strictModeConfirm(Object lan) {
    return '켜면 Myntra가 연결되어 있지 않은 동안에는 재시작한 뒤에도 인터넷에 나갈 수 없습니다. 연결을 끊거나 종료할 때 차단을 유지하는 것은 관리자 없이 선택할 수 있고, Myntra 없이 직접 연결하거나 엄격 모드를 끄려면 관리자 승인이 필요합니다. 보호 일시 중지는 사용할 수 없습니다. 로컬 네트워크는 다음 범위로만 제한되며 나중에 넓힐 수 없습니다: $lan. Mac에서는 Myntra를 삭제하기 전에 엄격 모드를 꺼 주세요.';
  }

  @override
  String get strictModeNoLan => '없음';

  @override
  String get strictModeUnavailable =>
      '엄격 모드를 쓰려면 Myntra 코어에 관리자 권한이 있어야 합니다. 눌러서 승인한 뒤 엄격 모드를 다시 켜세요.';

  @override
  String get strictModeOffAdminPrompt => '엄격 모드를 끄려면 Myntra에 관리자 암호가 필요합니다.';

  @override
  String get coreAuthorizePrompt =>
      '킬 스위치로 이 Mac을 보호하려면 Myntra에 관리자 암호가 필요합니다.';

  @override
  String get reauthorizeCore => '다시 승인';

  @override
  String get coreNotAuthorized =>
      'Myntra 코어에 관리자 권한이 없습니다. 렌치를 누르고 시스템 안내에 따라 다시 승인하세요.';

  @override
  String get coreNeedsAdminAccount =>
      '보호에는 관리자 계정이 필요합니다. 이 계정을 관리자로 바꾸거나 관리자 계정으로 로그인한 뒤 Myntra를 종료하고 다시 여세요.';

  @override
  String get coreNeedsApplicationsFolder =>
      'Myntra를 종료하고 \'응용 프로그램\' 폴더로 옮긴 뒤 그곳에서 열어야 이 Mac을 보호할 수 있습니다.';

  @override
  String get allowDirectAdminPrompt =>
      'Myntra가 다시 연결되거나 시작될 때까지, 또는 컴퓨터를 다시 시작할 때까지 이 컴퓨터가 Myntra 없이 인터넷에 직접 연결되도록 하려면 관리자 암호가 필요합니다.';

  @override
  String get strictNeedsAdmin => '변경된 것이 없습니다. 엄격 모드에서는 이 단계에 관리자 승인이 필요합니다.';

  @override
  String get reconnect => '다시 연결';

  @override
  String get runReconnecting => '다시 연결 중…';

  @override
  String get runReconnectingBlocked => '네트워크 차단됨, 다시 연결 중…';

  @override
  String get runLost => '다시 연결하지 못했습니다';

  @override
  String get runLostBlocked => '네트워크 차단됨, 다시 연결하지 못했습니다';

  @override
  String get reconnectNeedsAdmin => '다시 연결하려면 관리자 승인이 필요합니다';

  @override
  String get guardHeld => '연결 전까지 모두 차단';

  @override
  String get guardHeldDesc => '엄격 모드에서는 Myntra가 연결되어 있지 않은 동안 아무것도 내보내지 않습니다.';

  @override
  String get allowDirect => '직접 연결 허용…';

  @override
  String get guardAllowedUntilRestart => '직접 연결 허용됨';

  @override
  String get guardAllowedDesc =>
      '관리자가 Myntra가 다시 연결되거나 시작될 때까지, 또는 컴퓨터를 다시 시작할 때까지 Myntra 없이 직접 연결하도록 허용했습니다.';

  @override
  String get strictDisconnectTitle => '연결을 끊을까요?';

  @override
  String get strictDisconnectMessage =>
      '엄격 모드가 켜져 있습니다. 연결을 끊으면 관리자가 직접 연결을 허용하지 않는 한 이 컴퓨터는 오프라인 상태로 유지됩니다.';

  @override
  String get strictDisconnectKeepBlocked => '끊고 차단 유지';

  @override
  String get strictDisconnectAllow => '끊고 직접 연결 허용…';

  @override
  String get strictQuitTitle => 'Myntra를 종료할까요?';

  @override
  String get strictQuitMessage =>
      '엄격 모드가 켜져 있습니다. 종료하면 관리자가 직접 연결을 허용하지 않는 한 이 컴퓨터는 오프라인 상태로 유지됩니다.';

  @override
  String get strictQuitKeepBlocked => '종료하고 차단 유지';

  @override
  String get strictQuitAllow => '종료하고 직접 연결 허용…';

  @override
  String get allowDirectFailed =>
      '직접 연결을 허용하지 못해 이 컴퓨터는 계속 오프라인입니다. \'직접 연결 허용\'을 다시 시도하세요.';

  @override
  String get strictPauseBlocked => '엄격 모드에서는 보호를 일시 중지할 수 없습니다. 먼저 엄격 모드를 끄세요.';

  @override
  String strictLanRefused(Object entries) {
    return '엄격 모드는 켤 때 정한 로컬 네트워크에만 연결합니다. 추가되지 않음: $entries';
  }

  @override
  String get lanAllowList => 'LAN 허용 목록';

  @override
  String get lanAllowListDesc =>
      '로컬 네트워크 기기도 차단됩니다. 사용하는 기기를 추가하세요. 예: NAS 192.168.1.10, 서브넷 전체는 192.168.1.0/24. 화면 미러링 대상, AirPlay 기기, 프린터를 찾으려면 224.0.0.251과 239.255.255.250도 추가해야 하고, AirDrop에는 fe80::/10이 필요합니다. 공유기나 공유기가 포함된 서브넷을 허용하면 프로그램이 공유기에 실제 공인 IP를 물어볼 수 있습니다.';

  @override
  String get lanAllowListInvalid =>
      '192.168.1.10이나 192.168.1.0/24처럼 로컬 네트워크 주소나 서브넷을 입력하세요';

  @override
  String get allowAnyway => '그래도 허용';

  @override
  String lanAllowRouterConfirm(String entries, String router) {
    return '$entries에 라우터 $router가 포함됩니다. 이 컴퓨터의 어떤 프로그램이든 보호를 우회해 라우터에서 실제 공인 IP를 알아낼 수 있게 됩니다. 그래도 허용할까요?';
  }

  @override
  String lanAllowSubnetConfirm(String entries) {
    return '$entries는 서브넷 전체입니다. 여기나 나중에 연결할 네트워크에서 라우터가 포함되면, 이 컴퓨터의 어떤 프로그램이든 그 라우터에서 실제 공인 IP를 알아낼 수 있습니다. 그래도 허용할까요?';
  }

  @override
  String get wslRestart => 'WSL 다시 시작';

  @override
  String get wslRestartMessage =>
      'WSL이 아직 이전 네트워크 방식으로 실행 중일 수 있습니다. 이 방식은 Myntra가 예기치 않게 종료되는 등 터널이 끊긴 동안 보호를 우회합니다. 다시 시작하면 Windows가 통신을 대신 처리해 다른 프로그램처럼 보호됩니다. 다시 시작하면 WSL에서 실행 중인 모든 프로그램이 종료됩니다. 다시 시작한 뒤 WSL에 네트워크가 없으면 wsl --update로 WSL을 업데이트하세요.';

  @override
  String get wslRestartPending =>
      'WSL이 멈추는 데 시간이 걸리고 있습니다. 다시 시작될 때까지는 이전 네트워크 방식을 유지합니다. 다음에 연결할 때 다시 묻겠습니다.';

  @override
  String get wslOutdatedTitle => 'WSL 업데이트';

  @override
  String get wslOutdatedMessage =>
      '이 컴퓨터의 WSL은 버전이 오래되어 Myntra가 보호할 수 없습니다. WSL 2의 프로그램이 보호를 우회해 실제 IP가 노출될 수 있습니다. wsl --update로 업데이트한 뒤 wsl --shutdown으로 다시 시작하세요.';

  @override
  String get protectionPaused => '보호 일시 중지됨';

  @override
  String get protectionPausedDesc => '재시작 후에도 트래픽이 바로 나갑니다. 연결하면 보호를 다시 시작합니다.';

  @override
  String get restartUnguarded => '재시작 후 연결할 때까지 차단하지 않음';

  @override
  String get restartUnguardedDesc =>
      '재시작 후 Myntra가 연결될 때까지 트래픽이 바로 나가고 실제 IP가 보입니다. Myntra를 \'응용 프로그램\' 폴더에 두고 한 번 연결하면 부팅할 때도 차단합니다.';

  @override
  String get connect => '연결';

  @override
  String get disconnect => '연결 해제';

  @override
  String get concordDisconnecting => '연결 해제 중…';

  @override
  String get concordConnectionFailed => 'Concord가 작업을 완료하지 못했습니다.';

  @override
  String get concordSessionEnded => 'Concord 세션이 예기치 않게 종료되었습니다.';

  @override
  String get concordFixtureMode => '합성 개발 데이터 — 네트워크 트래픽 없음';

  @override
  String get concordManualProxyOnly => '프록시를 수동으로 설정한 앱만 지원됩니다. 종료 후 다시 가져오세요.';

  @override
  String exitAddress(String address) {
    return '출구 $address';
  }

  @override
  String get exitChecking => '출구 주소 확인 중';

  @override
  String get exitUnavailable => '출구 주소를 확인할 수 없음';

  @override
  String currentNode(String name) {
    return '노드 $name';
  }

  @override
  String udpVia(String name) {
    return 'UDP는 $name 경유';
  }

  @override
  String get udpBlocked => 'UDP 차단됨';

  @override
  String get udpPairHint => '이 서버에는 naive와 같은 주소의 hy2 노드가 없습니다.';

  @override
  String get addServer => '서버 추가';

  @override
  String get addServerHint =>
      '공유 링크(naive+https://, naive+quic://, hysteria2://)나 구독 URL을 한 줄에 하나씩 붙여넣기';

  @override
  String get addServerEmpty => '먼저 링크를 붙여넣으세요';

  @override
  String serverLinksCount(int count) {
    return '서버 링크 $count개';
  }

  @override
  String subscriptionUrlsCount(int count) {
    return '구독 $count개';
  }

  @override
  String unreadableLinesCount(int count) {
    return '$count줄을 인식할 수 없습니다';
  }

  @override
  String nodeUsed(String size) {
    return '사용량 $size';
  }

  @override
  String get resetNodeUsage => '사용량 초기화';

  @override
  String get resetAllNodeUsage => '모든 서버 사용량 초기화';

  @override
  String nodeWarningHint(String service) {
    return '이 서버에서는 $service이(가) 고정 출구가 아니라 서버 자체 IP로 나갑니다.';
  }

  @override
  String get setTrafficQuota => '트래픽 한도 설정';

  @override
  String get quotaResetDay => '매월 초기화 날짜 (1–31)';

  @override
  String get quotaLimit => '월 트래픽 (GB)';

  @override
  String get quotaResetDayInvalid => '1부터 31 사이의 날짜를 입력하세요';

  @override
  String get quotaLimitInvalid => '0보다 큰 값을 입력하세요';

  @override
  String quotaUsed(String used, String limit) {
    return '사용 $used / $limit GB';
  }

  @override
  String quotaResetsIn(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days일 후 초기화',
    );
    return '$_temp0';
  }

  @override
  String get quotaLocalOnly => '이 기기만';

  @override
  String get quotaLocalOnlyDesc =>
      '이 컴퓨터가 Myntra를 통해 보낸 트래픽만 셉니다. 다른 기기는 포함되지 않으며, 제공업체의 과금 방식과 다를 수 있습니다(업로드와 다운로드를 모두 세거나 두 배로 세는 경우 등).';

  @override
  String get homeTipPurpose =>
      'Myntra는 AI 에이전트를 실행하는 컴퓨터를 위해 만들어졌습니다. 연결되어 있는 동안 모든 연결은 프록시를 거치거나 바로 차단되며, 에이전트도 다른 프로그램도 이를 우회할 수 없습니다.';

  @override
  String homeTipPurposeLanBlocked(String purpose) {
    return '$purpose 로컬 네트워크 기기도 기본적으로 차단됩니다. 공유기 관리 페이지, NAS와 공유 폴더, 프린터, 화면 미러링, AirPlay 등이 해당됩니다. 사용하려면 설정 › 일반의 LAN 허용 목록에 추가하세요. 무엇을 추가할지는 그곳에 안내되어 있습니다.';
  }

  @override
  String homeTipPurposeWithWsl(String purpose) {
    return '$purpose WSL 2도 똑같이 보호됩니다. 통신을 Windows가 대신 주고받기 때문에 WSL 안에서는 ping이 되지 않습니다.';
  }

  @override
  String homeTipPurposeWslOutdated(String purpose) {
    return '$purpose 다만 이 컴퓨터의 WSL은 버전이 오래되어 보호되지 않습니다. wsl --update로 업데이트하기 전까지 WSL 2의 프로그램은 보호를 우회할 수 있습니다.';
  }

  @override
  String get homeTipRouting =>
      '전역: 모든 트래픽을 강제로 프록시로 보냅니다.\n중국 직결: 현지 앱은 로컬 네트워크를 사용합니다(WeChat, KakaoTalk, Naver, 러시아의 VK와 Yandex, 이란의 Rubika와 Digikala 등). 나머지는 모두 프록시를 거칩니다.';

  @override
  String get homeTipServers =>
      '링크를 붙여 넣어 서버를 추가하세요. 다른 방법은 「서버」 페이지에 있습니다. 탭하면 전환됩니다.';

  @override
  String get homeTipNext => '다음';

  @override
  String get homeTipSkip => '건너뛰기';

  @override
  String get homeTipDone => '알겠어요';

  @override
  String get showHomeTipsAgain => '도움말 다시 보기';

  @override
  String get panelServers => '서버';

  @override
  String get mintyxPanel => 'Mintyx 패널';

  @override
  String get addPanelServer => 'Mintyx 패널 추가';

  @override
  String get addPanelServerHint => '패널의 연결 코드를 붙여 넣거나 주소와 API 토큰을 입력하세요.';

  @override
  String get panelNameHint => '이름(선택)';

  @override
  String get panelAddressHint => '주소, https://…';

  @override
  String get panelTokenHint => 'API 토큰, mtx_…';

  @override
  String panelPinnedCertificate(String fingerprint) {
    return '고정된 인증서 SHA-256: $fingerprint';
  }

  @override
  String get panelPlainHttpWarning =>
      '암호화되지 않은 HTTP입니다. 토큰과 패널 응답이 평문으로 전송됩니다.';

  @override
  String get panelTrustCertificate => '이 인증서를 신뢰할까요?';

  @override
  String panelTrustCertificateDesc(String host, String fingerprint) {
    return '시스템이 $host의 인증서를 신뢰하지 않습니다. 이 SHA-256 지문이 서버의 지문과 같을 때만 신뢰하세요:\n\n$fingerprint';
  }

  @override
  String get trust => '신뢰';

  @override
  String get panelReplaceCertificate => '인증서를 교체할까요?';

  @override
  String panelReplaceCertificateDesc(String name, String current, String next) {
    return '패널 “$name”은(는) 다른 인증서로 추가되어 있습니다. 패널의 인증서를 직접 바꾼 경우에만 교체하세요. 그렇지 않다면 누군가 연결을 가로채려는 것일 수 있습니다.\n\n현재: $current\n새 인증서: $next';
  }

  @override
  String get panelSystemTrust => '시스템이 신뢰하는 모든 인증서';

  @override
  String get panelLinkNotPanel => 'Mintyx 패널 연결 코드가 아닙니다';

  @override
  String get panelLinkInvalidUrl => '패널의 http:// 또는 https:// 주소를 입력하세요';

  @override
  String get panelLinkInvalidToken => 'API 토큰은 mtx_로 시작합니다';

  @override
  String get panelLinkInvalidFingerprint => '인증서 지문은 16진수 64자여야 합니다';

  @override
  String get panelCertificateChanged =>
      '패널의 인증서가 추가할 때와 다릅니다. 갱신되었다면 새 연결 코드로 패널을 다시 추가하세요.';

  @override
  String get panelCertificateUntrusted => '패널의 인증서를 신뢰할 수 없습니다';

  @override
  String get panelNotMintyx => '이 주소에서 Mintyx 패널이 응답하지 않습니다';

  @override
  String get panelUnauthorized => '패널이 토큰을 거부했습니다. 취소되었을 수 있습니다';

  @override
  String get panelReadOnly => '이 토큰은 읽기 전용입니다';

  @override
  String get panelRateLimited => '요청이 너무 많습니다. 잠시 후 다시 시도하세요';

  @override
  String panelRequestFailed(int status) {
    return '패널이 요청을 거부했습니다(HTTP $status)';
  }

  @override
  String get panelTokenMissing => '이 기기에 이 패널의 토큰이 없습니다. 다시 추가하세요';

  @override
  String get panelSecretStoreFailed => '시스템 자격 증명 저장소를 사용할 수 없습니다';

  @override
  String profileSecretUnavailable(Object label) {
    return '“$label”의 링크는 시스템 자격 증명 저장소에 보관되어 있지만 읽지 못했습니다. 잠금을 해제한 뒤 다시 시도하거나 편집에서 링크를 다시 입력하세요.';
  }

  @override
  String get panelUnreachable => '연결할 수 없음';

  @override
  String get panelNeedsPairing => '다시 연결해야 함';

  @override
  String panelNeedsPairingSsh(String host, String port) {
    return 'Mintyx 배포 프로그램을 열고 이 서버에 연결한 뒤(주소 $host, SSH 포트 $port) 클라이언트로 Myntra를 고르고 “Re-pair only”에 체크한 다음 “Deploy”를 누르세요. 서버의 계정과 라인은 바뀌지 않습니다.';
  }

  @override
  String get mintyxGetDeployer => 'Mintyx 배포 프로그램 받기';

  @override
  String get panelRepairTerminal => '터미널을 쓸 줄 안다면 이 컴퓨터에서 다음 명령을 실행해도 됩니다:';

  @override
  String get panelNeedsPairingDirect => '패널에서 새 연결 코드를 만든 뒤 서버를 다시 추가하세요.';

  @override
  String get panelConnectionConnected => '연결됨';

  @override
  String get panelConnectionReconnecting => '다시 연결 중';

  @override
  String get panelConnectionDisconnected => '연결 끊김';

  @override
  String get panelConnectionReconnect => '다시 연결';

  @override
  String get panelConnectionLastError => '최근 오류';

  @override
  String panelRestoreAdded(int count) {
    return '서버 $count대를 다시 추가했습니다.';
  }

  @override
  String panelRestoreRefilled(int count) {
    return '이 컴퓨터에 이미 있던 서버 $count대는 연결 정보가 없어 백업에서 다시 채웠습니다.';
  }

  @override
  String panelRestoreReplaced(int count) {
    return '이 컴퓨터에 이미 있던 서버 $count대는 연결 정보가 더 이상 작동하지 않아 백업의 것으로 바꿨습니다.';
  }

  @override
  String panelRestoreWorking(int count) {
    return '그중 $count대에 연결할 수 있습니다.';
  }

  @override
  String panelRestoreKept(int count) {
    return '서버 $count대는 이 컴퓨터에 이미 있어 그대로 두었습니다.';
  }

  @override
  String get panelRestoreNewer =>
      '이 백업의 서버는 더 최신 버전의 Myntra에서 만들어져 복원하지 않았습니다. Myntra를 업데이트한 뒤 다시 복원하세요.';

  @override
  String get panelRestoreUnreadable =>
      '이 백업의 서버 연결 정보 중 일부를 읽을 수 없어 복원하지 않았습니다.';

  @override
  String get xrayStopped => 'Xray 중지됨';

  @override
  String get panelXrayRestartingOften => 'Xray가 자주 재시작됨';

  @override
  String panelServerLinesIssue(String verdict, String lines) {
    return '$verdict: $lines';
  }

  @override
  String panelServersOk(int count) {
    return '$count대 정상';
  }

  @override
  String panelServersNeedAttention(int count) {
    return '$count대 확인 필요';
  }

  @override
  String get panelUngrouped => '그룹 없음';

  @override
  String get panelMoveToGroup => '그룹으로 이동';

  @override
  String get panelNewGroup => '새 그룹…';

  @override
  String get panelGroupName => '그룹 이름';

  @override
  String get panelRemoveFromGroup => '그룹에서 빼기';

  @override
  String get panelAllVisitors => '모든 방문자';

  @override
  String get panelAllVisitorsEmpty => '방문자가 없습니다';

  @override
  String get panelAllServers => '모든 서버';

  @override
  String get panelGroups => '그룹';

  @override
  String get panelSortLastActive => '최근 활동';

  @override
  String get panelSortUsage => '사용량';

  @override
  String panelVisitorLastActive(String time) {
    return '최근 활동: $time';
  }

  @override
  String get panelLastActiveNever => '없음';

  @override
  String get panelHost => '호스트';

  @override
  String get panelHostUptime => '가동 시간';

  @override
  String panelHostUptimeDays(int days, int hours) {
    return '$days일 $hours시간';
  }

  @override
  String panelHostUptimeHours(int hours, int minutes) {
    return '$hours시간 $minutes분';
  }

  @override
  String panelHostUptimeMinutes(int minutes) {
    return '$minutes분';
  }

  @override
  String get panelHostLoad => '부하';

  @override
  String panelHostCpus(int count) {
    return '$count코어';
  }

  @override
  String get panelHostMemory => '메모리';

  @override
  String panelHostMemoryValue(String available, String total) {
    return '사용 가능 $available / 전체 $total';
  }

  @override
  String panelHostDisk(String mount) {
    return '디스크 $mount';
  }

  @override
  String get panelHostDisks => '디스크';

  @override
  String panelHostDiskValue(String free, String total) {
    return '남은 공간 $free / 전체 $total';
  }

  @override
  String get panelOverviewAllGood => '모두 정상';

  @override
  String panelOverviewNeedsAttention(int count) {
    return '$count건 확인 필요';
  }

  @override
  String get panelOverviewXrayDown => 'Xray가 실행되고 있지 않음';

  @override
  String get panelOverviewStopped => '중지됨';

  @override
  String get panelOverviewNotFound => '찾을 수 없음';

  @override
  String get panelOverviewXrayStoppedDetail =>
      'Xray가 다시 실행될 때까지 모든 라인이 작동하지 않습니다.';

  @override
  String get panelOverviewXrayMissingDetail => '배포 프로그램을 다시 실행하면 설치됩니다.';

  @override
  String panelOverviewXrayRestarts(int count) {
    return '최근 1시간 동안 $count번 재시작됨';
  }

  @override
  String get panelOverviewCaddyMissing => 'Caddy가 설치되지 않음';

  @override
  String panelOverviewFirewallClosed(int count) {
    return '방화벽이 라인 $count개를 막고 있음';
  }

  @override
  String panelOverviewFirewallUnknown(int count) {
    return '라인 $count개의 포트를 직접 열어야 할 수 있음';
  }

  @override
  String get panelOverviewRttOn => '작동 중';

  @override
  String panelOverviewRttConnections(int count) {
    return '지금까지 연결 $count개를 맞춤';
  }

  @override
  String get panelOverviewSshPassword => 'SSH가 비밀번호 로그인을 허용함';

  @override
  String get panelOverviewSshPasswordDetail =>
      '봇이 쉬지 않고 비밀번호를 추측하므로, 키 로그인으로 바꾸면 추측할 수 없게 됩니다.';

  @override
  String panelOverviewLinesOn(int chained) {
    return '사용 중 · 출구 경유 $chained';
  }

  @override
  String get panelHostUnavailable => '읽을 수 없음';

  @override
  String panelHostDiskFull(String mount) {
    return '디스크 $mount 거의 가득 참';
  }

  @override
  String panelHostDiskLow(String mount) {
    return '디스크 $mount 공간 부족';
  }

  @override
  String get panelHostMemoryOut => '메모리 거의 소진';

  @override
  String get panelHostMemoryLow => '사용 가능한 메모리 부족';

  @override
  String get panelHostLoadHigh => '부하 높음';

  @override
  String get panelHostDiskFullHint =>
      '디스크가 거의 가득 찼습니다. 서버에서 journalctl --vacuum-size=100M을 실행하면 오래된 로그를 지울 수 있습니다.';

  @override
  String get panelHostMemoryOutHint =>
      '메모리가 거의 소진되었습니다. \'앱\'에서 htop을 설치하면 무엇이 메모리를 쓰는지 볼 수 있고, 스왑을 추가해도 도움이 됩니다.';

  @override
  String get panelActivityMonitor => '활성 상태 보기';

  @override
  String panelLinesCount(int count) {
    return '라인 $count개';
  }

  @override
  String panelVisitorsCount(int count) {
    return '방문자 $count명';
  }

  @override
  String get panelLines => '라인';

  @override
  String get panelVisitors => '방문자';

  @override
  String get restartXray => 'Xray 재시작';

  @override
  String get restartXrayTip => 'Xray가 재시작되는 동안 이 서버를 거치는 연결이 끊깁니다.';

  @override
  String get openInBrowser => '브라우저에서 열기';

  @override
  String get refresh => '새로 고침';

  @override
  String removePanelServerTip(String name) {
    return '$name을(를) 제거할까요? 이 기기의 토큰도 삭제되며 패널 자체는 바뀌지 않습니다.';
  }

  @override
  String get importAsProfile => '내 서버에 추가';

  @override
  String importVisitorTip(String name) {
    return '$name의 링크를 내 서버에 추가할까요?';
  }

  @override
  String get profileAlreadyAdded => '이미 내 서버에 있습니다';

  @override
  String get visitorQuotaReached => '한도 초과';

  @override
  String get visitorExpired => '만료됨';

  @override
  String panelUsage(String used, String quota) {
    return '$used / $quota';
  }

  @override
  String get panelUnsupported => 'Mintyx 패널은 Windows와 macOS에서 관리할 수 있습니다';

  @override
  String get panelOutdated => 'Myntra에서 라인을 켜고 끄려면 이 서버의 Mintyx를 업데이트하세요';

  @override
  String get panelListSaveFailed => '서버 목록을 저장하지 못했습니다';

  @override
  String get panelLineMissing => '이 라인은 패널에 더 이상 없습니다';

  @override
  String panelLineRefused(String message) {
    return '패널이 이 라인을 변경할 수 없습니다: $message';
  }

  @override
  String get panelManualConnect => '공개 패널에 직접 수동 연결';

  @override
  String panelServerAdded(String name) {
    return '서버 $name을(를) 추가했습니다';
  }

  @override
  String get panelSshHostKeyChanged =>
      '서버의 SSH 호스트 키가 고정된 키와 일치하지 않습니다. mintyx-deploy로 다시 연결하세요.';

  @override
  String get panelSshAuthFailed => '서버가 SSH 키 인증을 거부했습니다. 서버를 다시 연결하세요';

  @override
  String get panelSshChannelFailed => 'SSH 터널로 서버의 패널에 연결할 수 없습니다';

  @override
  String get panelSshConnectFailed => '서버에 SSH로 연결할 수 없습니다';

  @override
  String get panelSshKeyInvalid => '이 서버에 저장된 SSH 키가 올바르지 않습니다. 다시 연결하세요';

  @override
  String get refreshSubscription => '구독 새로 고침';

  @override
  String get refreshSubscriptions => '로컬 구독 새로 고침';

  @override
  String refreshVisitorTip(String name) {
    return '터널을 통해 $name의 최신 구독을 가져올까요?';
  }

  @override
  String get subscriptionRefreshed => '구독을 새로 고쳤습니다';

  @override
  String panelNotApplied(String message) {
    return '저장했지만 Xray가 새 설정을 적용하지 못했습니다: $message';
  }

  @override
  String get panelPortTaken => '이 포트는 이미 사용 중입니다. 다른 포트를 사용해 보세요';

  @override
  String get panelNameTaken => '이미 사용 중인 이름입니다';

  @override
  String get panelSecretTaken =>
      '다른 방문자가 이미 이 UUID를 사용하고 있습니다. 자동 생성된 경우 다시 시도하세요.';

  @override
  String get panelHy2SecretTaken =>
      '다른 방문자가 이미 이 Hysteria2 비밀번호를 사용합니다 (Hysteria2는 비밀번호만으로 방문자를 구분합니다)';

  @override
  String get panelSubTokenTaken => '구독 토큰이 다른 방문자와 겹쳤습니다. 다시 시도하세요.';

  @override
  String get panelNoCaddy =>
      '이 서버에는 Naive 라인에 필요한 Caddy가 없습니다. 배포 프로그램을 다시 실행하면 설치됩니다.';

  @override
  String get panelRttNoXray =>
      '이 서버의 Xray는 아직 지원하지 않아 켜도 효과가 없습니다. “서버 구성 요소 업그레이드”를 실행하면 지원하는 것으로 바뀝니다.';

  @override
  String get panelRttNoCaddy =>
      '이 서버의 Caddy는 아직 지원하지 않아 Naive 라인으로 들어온 방문자는 빠집니다. “서버 구성 요소 업그레이드”를 실행하면 지원하는 것으로 바뀝니다.';

  @override
  String get panelRttUnsupported =>
      '서버의 시스템이 너무 오래되었습니다. Linux 커널 6.1 이상이 필요합니다(Debian 12부터 해당합니다). 웹사이트에는 여전히 이 서버의 지연 시간이 보입니다.';

  @override
  String get panelRttInterface =>
      '이 서버에서 일부 웹사이트로 가는 경로가 이더넷이 아닌 인터페이스(예: IPv6용 터널)를 지납니다. 그런 웹사이트에는 여전히 이 서버의 지연 시간이 보입니다.';

  @override
  String get panelRttConflict =>
      '이 서버의 네트워크 인터페이스를 관리하는 다른 프로그램(예: 속도 제한)이 막고 있거나, 웹사이트의 응답이 다른 인터페이스로 들어옵니다. 웹사이트에는 여전히 이 서버의 지연 시간이 보입니다.';

  @override
  String get panelRttRefused =>
      '서버의 커널이 받아들이지 않았습니다(컨테이너형 VPS에서 흔합니다). 웹사이트에는 여전히 이 서버의 지연 시간이 보입니다.';

  @override
  String get panelCertNoAddress =>
      '이 도메인에는 아직 DNS 레코드가 없습니다. 도메인 업체에서 서버 IP를 가리키도록 설정하고 몇 분 뒤 다시 시도하세요.';

  @override
  String get panelCertElsewhere =>
      '이 도메인이 이 서버를 가리키지 않습니다. DNS 레코드를 확인하세요. Cloudflare 같은 CDN 프록시가 켜져 있다면 이 도메인에서는 끄세요.';

  @override
  String get panelCertPort80Busy =>
      '서버의 80 포트를 다른 프로그램이 쓰고 있습니다. 인증서를 신청하려면 이 포트가 필요합니다. 직접 설치한 Nginx나 Caddy 같은 프로그램을 먼저 멈추세요.';

  @override
  String get panelCertUnreachable =>
      'Let\'s Encrypt가 외부에서 서버의 80 포트에 접속하지 못했습니다. 패널은 ufw / firewalld에서 이미 허용했습니다. 클라우드 업체의 보안 그룹에서도 80/tcp를 허용하세요.';

  @override
  String get panelCertWrongAnswer =>
      'Let\'s Encrypt가 이 도메인의 80 포트에 접속했을 때 이 패널이 아닌 다른 곳이 응답했습니다. 도메인이 아직 다른 서버를 가리키는지, CDN 뒤에 있는지 확인하세요.';

  @override
  String get panelCertRateLimited =>
      '신청이 너무 잦아 Let\'s Encrypt가 당분간 이 도메인에 인증서를 발급하지 않습니다. 잠시 뒤(보통 1시간 후) 다시 시도하세요.';

  @override
  String get panelCertCaUnreachable =>
      '서버에서 Let\'s Encrypt에 접속하지 못했습니다. 잠시 뒤 다시 시도하세요.';

  @override
  String panelCertCaRefused(String message) {
    return 'Let\'s Encrypt가 이 도메인에 인증서를 발급하지 않았습니다($message)';
  }

  @override
  String panelInvalid(String message) {
    return '입력한 내용에 문제가 있습니다 ($message)';
  }

  @override
  String get panelNotFound => '해당 항목이 더 이상 없습니다';

  @override
  String get panelInternalError => '패널에서 내부 오류가 발생했습니다';

  @override
  String get panelManage => '관리';

  @override
  String get panelExitsAndRouting => '출구와 경로';

  @override
  String get panelRules => '분류 규칙';

  @override
  String get panelReach => '중국 본토에서의 연결성';

  @override
  String get panelAttacks => '공격 기록';

  @override
  String get panelApps => '앱';

  @override
  String get panelAudit => '작업 기록';

  @override
  String get panelEngineLogs => 'Xray 로그';

  @override
  String get panelSettingsTitle => '패널 설정';

  @override
  String get panelAddLine => '라인 추가';

  @override
  String get panelAddVisitor => '방문자 추가';

  @override
  String get panelDesktopWindow => '윈도우';

  @override
  String get panelDesktopZoom => '확대/축소';

  @override
  String get panelDesktopNextWindow => '다음 윈도우';

  @override
  String get panelDesktopTileWindows => '모든 윈도우 보기';

  @override
  String get panelAppCenter => '앱 센터';

  @override
  String get panelQuickOpen => '빠른 열기';

  @override
  String get panelQuickOpenHint => '페이지, 라인, 방문자 또는 서버로 이동';

  @override
  String get panelQuickOpenSections => '섹션';

  @override
  String get panelQuickOpenManagement => '관리 기능';

  @override
  String get xrayNotFound => 'Xray를 찾을 수 없음';

  @override
  String get panelCaddyMissing => '설치되지 않음';

  @override
  String get panelCaddyIdle => '대기 중: 켜진 Naive 라인이 없음';

  @override
  String panelStartedAt(String time) {
    return '패널 시작: $time';
  }

  @override
  String get panelSshPasswordWarning =>
      '이 서버의 SSH는 아직 비밀번호 로그인을 허용합니다. 봇이 쉬지 않고 비밀번호를 추측하므로, 키 로그인으로 바꾸면 추측할 수 없게 됩니다.';

  @override
  String get panelSshKeyGuide => '바꾸는 방법 보기';

  @override
  String get panelAccount => '계정 및 보안';

  @override
  String get panelLoadFailed => '불러오지 못했습니다';

  @override
  String get panelFeatureOutdated =>
      '이 서버의 Mintyx가 오래되어 이 기능이 없습니다. Mintyx를 업데이트한 뒤 다시 시도하세요.';

  @override
  String panelLinesSummary(int total, int enabled, int chained) {
    return '$total개 · 사용 중 $enabled · 출구 경유 $chained';
  }

  @override
  String get panelLinesEmpty => '아직 라인이 없습니다. 먼저 하나 만든 다음 방문자에게 공유하세요.';

  @override
  String get panelVisitorsEmpty => '아직 방문자가 없습니다. 추가한 뒤 구독을 보내 주세요.';

  @override
  String panelLinesFirewallUnknown(String rules) {
    return '패널이 아는 방화벽을 찾지 못했습니다(실행 중인 ufw나 firewalld가 없으며, 직접 작성한 nftables 규칙일 수 있습니다). 그래서 포트를 열지 않았습니다. 서버에 방화벽이 있다면 다음을 직접 여세요: $rules.';
  }

  @override
  String panelLinesFirewallClosed(String rules) {
    return '서버 방화벽이 다음 포트를 허용하지 않습니다: $rules. 포트 열기에 실패했거나(작업 기록 참고) 이 패널보다 먼저 만든 라인일 수 있습니다. 직접 열거나, 라인을 열어 한 번 저장해 패널이 열게 하세요.';
  }

  @override
  String get panelLineNew => '새 라인';

  @override
  String get panelLineEdit => '라인 편집';

  @override
  String get panelLineType => '라인 유형';

  @override
  String get panelLineTypeLocked => '라인 유형은 만든 뒤에 바꿀 수 없습니다.';

  @override
  String get panelLineForward => '포트 포워딩';

  @override
  String get panelLineRealityDesc =>
      '가장 간편한 선택: 도메인과 인증서가 필요 없고, 큰 웹사이트에 접속하는 것처럼 보입니다.';

  @override
  String get panelLineXhttpDesc => '일반 HTTPS라 CDN 뒤에 둘 수 있습니다. 도메인이 필요합니다.';

  @override
  String get panelLineHysteria2Desc =>
      'UDP 기반이라 네트워크가 나쁠 때 더 빠릅니다. 도메인과 인증서가 필요합니다.';

  @override
  String get panelLineNaiveDesc =>
      'Chrome과 똑같은 방식으로 HTTPS에 연결하므로 웹 브라우징처럼 보입니다. 도메인과 인증서가 필요합니다.';

  @override
  String get panelLineForwardDesc =>
      '이 포트로 들어온 트래픽을 다른 기기의 포트로 그대로 넘깁니다. 예를 들어 이 서버의 공인 IP로 외부에 열려 있지 않은 서비스에 접속할 수 있습니다. 방문자와 구독은 없습니다.';

  @override
  String get panelLineRegion => '서버 지역';

  @override
  String get panelLineRegionHelp =>
      '이 서버가 있는 곳입니다. 패널이 그 지역의 큰 사이트 중 가장 빠른 곳을 위장 사이트로 고르며, 1분쯤 걸릴 수 있습니다.';

  @override
  String get panelRegionAuto => '모름(자동 선택)';

  @override
  String get panelRegionJp => '일본';

  @override
  String get panelRegionKr => '한국';

  @override
  String get panelRegionHk => '홍콩';

  @override
  String get panelRegionTw => '대만';

  @override
  String get panelRegionSg => '싱가포르';

  @override
  String get panelRegionUs => '미국';

  @override
  String get panelRegionEu => '유럽';

  @override
  String get panelRegionOther => '기타 지역';

  @override
  String get panelLinePortInvalid => '포트는 1~65535 사이로 입력하세요';

  @override
  String get panelLineHost => '접속 주소';

  @override
  String get panelLineHostHelp => '접속 주소를 비워 두면 패널 설정의 공개 주소를 씁니다.';

  @override
  String get panelLineAdvanced => '고급 설정';

  @override
  String get panelLineListen => '수신 주소';

  @override
  String get panelLineListenAll => '모든 주소';

  @override
  String get panelLineListenHelp =>
      '수신 주소를 지정하면 라인은 서버의 그 IP에서만 연결을 받습니다. 예를 들어 공인 IPv4만 지정하면 IPv6에서는 받지 않습니다. 네트워크 인터페이스의 주소여야 합니다 (NAT 뒤의 클라우드 서버라면 사설 주소).';

  @override
  String get panelLineRealityPortHelp =>
      'REALITY는 443 포트를 씁니다. 다른 프로그램이 443을 쓰고 있으면 저장할 때 패널이 그 프로그램을 멈추고(시스템 서비스는 재부팅 후에도 꺼져 있도록 비활성화됨) 작업 기록에 남깁니다.';

  @override
  String get panelLineRealityPortRisk =>
      '443이 아님: 흔치 않은 포트에서 큰 웹사이트를 흉내 내는 TLS 서버는 눈에 띄어 식별·차단되기 쉽습니다. 443을 이미 다른 라인이 쓰고 있거나, 자신의 중계 서버만 이 라인에 접속할 때만 이렇게 쓰세요.';

  @override
  String get panelLineEnabled => '이 라인 사용';

  @override
  String get panelLineCoverSite => '위장 사이트';

  @override
  String get panelLineServerNamesHelp =>
      '다른 사람에게는 기기가 위장 사이트에 접속하는 것으로 보입니다. 서버와 가깝고 TLS 1.3과 HTTP/2를 지원하는 큰 사이트의 도메인을 입력하세요(본인 사이트가 아니어도 됩니다). 여러 개는 쉼표로 구분하며, 공유 링크에는 첫 번째가 쓰입니다.';

  @override
  String get panelLineTargetKind => '인식하지 못한 연결';

  @override
  String get panelLineTargetSite => '웹사이트';

  @override
  String panelLineTargetNaive(String name, String domain) {
    return 'Naive 라인 “$name” ($domain)';
  }

  @override
  String get panelLineTargetNaiveHelp =>
      'Naive 라인에 넘기면 두 라인이 이 포트를 함께 씁니다. Naive 라인은 이 서버 안에서만 수신하고, 그 방문자는 이 라인의 포트로 접속하며, 공유 링크와 구독도 자동으로 맞춰집니다. 위장 사이트에는 Naive 라인의 도메인이 들어가야 합니다.';

  @override
  String get panelLineTarget => '전달 대상';

  @override
  String get panelLineTargetHelp =>
      '내 기기가 아닌 연결은 전달 대상으로 그대로 넘겨져 서버가 그 사이트처럼 보입니다. 보통 “위장 사이트:443”을 입력합니다.';

  @override
  String get panelLineShortIds => '짧은 ID';

  @override
  String get panelLineShortIdHelp =>
      '짧은 ID는 자동으로 만들어졌으니 보통 그대로 두면 됩니다. 여러 개는 쉼표로 구분하며, 공유 링크에는 첫 번째가 쓰입니다.';

  @override
  String get panelLineShortIdInvalid => '짧은 ID는 최대 16자리, 짝수 자릿수의 16진수입니다';

  @override
  String get panelLineAllowNoShortId => '짧은 ID를 보내지 않는 클라이언트도 허용';

  @override
  String get panelLineGenerate => '자동 생성';

  @override
  String get panelKeepCurrent => '변경 안 함';

  @override
  String get panelLinePrivateKeyHelp =>
      '개인 키를 비워 두면 키 쌍이 만들어집니다. 다른 패널에서 라인을 옮겨 온다면 xray x25519가 출력한 개인 키를 입력하세요. 공개 키는 그로부터 계산되므로 클라이언트를 바꿀 필요가 없습니다.';

  @override
  String get panelLinePrivateKeyHelpEdit =>
      '개인 키를 비워 두면 현재 키를 유지합니다. 입력하면 그 키로 바뀌고 공개 키도 함께 바뀝니다.';

  @override
  String get panelLinePublicKeyPending => '저장할 때 생성';

  @override
  String get panelLineSecurity => '암호화';

  @override
  String get panelLineSecurityTls => '이 서버에서 HTTPS';

  @override
  String get panelLineSecurityNone => 'CDN에 맡기기';

  @override
  String get panelLineSecurityHelp =>
      '도메인이 Cloudflare 같은 CDN으로 프록시된다면 암호화를 “CDN에 맡기기”로 고르세요. HTTPS는 CDN이 맡고 이 서버는 일반 HTTP를 받습니다. CDN을 쓰지 않으면 “이 서버에서 HTTPS”를 고르고 인증서를 입력하세요.';

  @override
  String get panelLineCertFile => '인증서 파일 경로';

  @override
  String get panelLineKeyFile => '개인 키 파일 경로';

  @override
  String get panelLinePath => '경로';

  @override
  String get panelLineObfsPassword => '난독화 비밀번호';

  @override
  String get panelLineObfsHelp =>
      '난독화 비밀번호를 설정하면 트래픽이 더 이상 Hysteria2처럼 보이지 않아 특징으로 UDP를 차단하는 네트워크에 대응할 수 있습니다. 비워 두면 난독화하지 않으며, 공유 링크에는 자동으로 들어갑니다.';

  @override
  String get panelLineCoverHelp =>
      '올바른 계정 없이 접속한 사람(예: 브라우저로 이 주소를 연 사람)에게는 위장 사이트가 보입니다. builtin을 입력하면 패널이 직접 만든 작은 사이트를 사용합니다(Mintyx 1.2.0 이상). 다른 사이트를 쓰려면 https://로 시작하고 도메인까지만 있는 주소(예: https://www.example.com)를 입력하세요. 비워 두면 빈 페이지가 보입니다.';

  @override
  String get panelLineForwardHost => '대상 주소';

  @override
  String get panelLineForwardPort => '대상 포트';

  @override
  String get panelLineForwardNetwork => '전송 프로토콜';

  @override
  String get panelLineForwardSources => '허용할 출발지';

  @override
  String get panelLineForwardHostHelp =>
      '대상 주소에는 대상 기기의 IP나 도메인을 입력합니다(서버와 같은 내부망이어도 됩니다). 단, 127.0.0.1, localhost 같은 이 서버 자신은 안 됩니다. 이 서버에서만 수신하는 서비스(Xray API 등)가 인터넷에 열리기 때문입니다.';

  @override
  String get panelLineForwardNetworkHelp =>
      '라인 하나는 프로토콜 하나만 전달합니다. TCP와 UDP를 모두 전달하려면 라인을 하나 더 만드세요. 포트 번호는 같아도 됩니다.';

  @override
  String get panelLineForwardSourcesHelp =>
      '이 IP 주소나 대역(예: 203.0.113.0/24)만 포트를 쓸 수 있습니다. 한 줄에 하나씩 또는 쉼표로 구분해 최대 64개까지이며, 그 밖의 주소는 바로 끊어집니다. 비워 두면 누구나 쓸 수 있습니다.';

  @override
  String get panelLineMatchRtt => '웹사이트에 방문자의 실제 지연 시간 보여 주기';

  @override
  String get panelLineMatchRttHelp =>
      '방문자가 중계 서버를 거쳐 들어올 때 씁니다. 끄면 웹사이트가 재는 TCP 지연 시간은 이 서버의 것이어서 몇 밀리초뿐인데 TLS 지연 시간은 방문자의 것이라, 둘을 비교하면 프록시임이 드러납니다. 켜면 둘이 일치합니다. 중계 서버에서 이 라인으로 연결하는 출구에도 “방문자까지의 거리 알려 주기”를 켜야 합니다. 대신 새로 연결할 때마다 왕복이 한 번 늘어나고 업로드도 처음에는 조금 느려지며, 방문자가 웹사이트에 직접 연결할 때와 같습니다.';

  @override
  String get panelLineCoverCdn =>
      '위장 사이트가 CDN 뒤에 있습니다. CDN 응답 헤더를 제거했으므로 이 라인이 사이트를 중계한다는 것이 드러나지 않습니다.';

  @override
  String panelLineCoverCdnNamed(String cdn) {
    return '위장 사이트가 $cdn 뒤에 있습니다. $cdn 응답 헤더를 제거했으므로 이 라인이 사이트를 중계한다는 것이 드러나지 않습니다.';
  }

  @override
  String panelLineDeleteTip(String name) {
    return '라인 “$name”을(를) 삭제할까요? 방문자의 공유 링크와 구독에서 빠지고, 이 라인으로 연결된 기기는 즉시 끊어집니다.';
  }

  @override
  String panelLineDeleteForwardTip(String name) {
    return '포트 포워딩 “$name”을(를) 삭제할까요? 이 포트의 전달이 즉시 멈추고, 이를 거치는 연결은 끊어집니다.';
  }

  @override
  String panelLineViaExit(String name) {
    return '출구 “$name” 경유';
  }

  @override
  String panelLineFirewallClosed(String rule) {
    return '서버 방화벽이 $rule을(를) 허용하지 않습니다. 직접 열거나, 라인을 한 번 저장해 패널이 열도록 하세요.';
  }

  @override
  String panelLineFirewallUnknown(String rule) {
    return '패널이 아는 방화벽을 찾지 못해 $rule을(를) 열지 않았습니다. 서버에 방화벽이 있다면 직접 여세요.';
  }

  @override
  String panelLineRttTrouble(String why) {
    return '“웹사이트에 방문자의 실제 지연 시간 보여 주기”가 적용되지 않았거나 일부 웹사이트에는 적용되지 않았습니다. $why';
  }

  @override
  String panelLineSources(int count) {
    return '출발지 $count개만';
  }

  @override
  String panelLineNaiveFront(String name, String port) {
    return 'REALITY 라인 “$name”의 $port 포트로 접속';
  }

  @override
  String panelLineNaiveFrontOff(String name) {
    return 'REALITY 라인 “$name”이(가) 꺼져 있어 이 라인에 접속할 수 없습니다';
  }

  @override
  String get panelLineNameHelp => '이름은 나만 보는 것입니다. 예: “도쿄 직결”.';

  @override
  String get panelLinePortHelp => '비어 있는 포트를 자동으로 골랐습니다. 서버 방화벽에서 허용해야 합니다.';

  @override
  String get panelLinePortHelpNaive =>
      '비어 있는 포트를 자동으로 골랐습니다(443은 REALITY용으로 남겨 둡니다). 서버 방화벽에서 이 TCP 포트를 허용해야 합니다.';

  @override
  String get panelLinePortHelpForward =>
      '이 서버에서 트래픽을 받는 포트로, 비어 있는 포트를 자동으로 골랐습니다. 패널이 아래에서 고른 TCP 또는 UDP로 방화벽에서 엽니다.';

  @override
  String get panelLineXhttpDomainHelp => '도메인은 이 서버(또는 CDN)를 가리켜야 합니다.';

  @override
  String get panelLinePathHelp =>
      '경로는 요청이 쓰는 URL 경로입니다. 무작위로 만들어졌으니 보통 그대로 두면 됩니다.';

  @override
  String get panelLineCertHelp =>
      '서버에 있는 인증서 파일(fullchain)과 짝이 되는 개인 키 파일의 전체 경로를 입력하세요.';

  @override
  String get panelLineCertSource => '인증서';

  @override
  String get panelLineCertAuto => '자동으로 발급';

  @override
  String get panelLineCertFiles => '서버에 있는 파일';

  @override
  String get panelLineCertAutoHelp =>
      '저장하면 패널이 도메인이 이 서버를 가리키는지 확인한 뒤 80 포트로 Let\'s Encrypt에 인증서를 신청합니다. 30초쯤 걸리며, 만료되기 전에 자동으로 갱신합니다. 클라우드 업체에 보안 그룹이 있으면 거기서 TCP 80을 허용하세요. 이 항목을 고르면 Let\'s Encrypt 가입자 약관에 동의하는 것입니다.';

  @override
  String get panelLineHysteria2DomainHelp =>
      '도메인은 인증서에 있는 도메인으로, 클라이언트가 서버를 확인하는 데 씁니다.';

  @override
  String get panelLineNaiveDomainHelp =>
      '도메인은 이 서버를 가리키고 인증서와 일치해야 합니다. 클라이언트가 이 도메인으로 접속해 서버를 확인하므로 이 라인에는 따로 접속 주소가 없습니다.';

  @override
  String get panelLineCreated => '라인을 만들었습니다';

  @override
  String get panelLineCreatedUseHere => '라인을 만들었습니다. 탭하면 이 컴퓨터에서 이 라인을 사용합니다.';

  @override
  String get panelLineUseHere => '이 컴퓨터에서 이 라인 사용';

  @override
  String panelLineUsedHere(String name) {
    return '“$name” 라인을 홈의 서버에 추가했습니다';
  }

  @override
  String panelLineAlreadyHere(String name) {
    return '“$name” 라인은 이미 홈의 서버에 있습니다';
  }

  @override
  String get panelLineHereNoVisitor =>
      '이 서버에는 라인 링크를 가져올 “Myntra” 방문자가 없습니다. 방문자에서 Myntra라는 방문자를 추가한 뒤 다시 시도하세요.';

  @override
  String panelLineHereNotAllowed(String name) {
    return '방문자 “Myntra”의 사용 가능한 라인에 “$name”이(가) 없습니다. 방문자에서 이 라인을 사용 가능한 라인에 추가한 뒤 다시 시도하세요.';
  }

  @override
  String panelLineHereNoLink(String name) {
    return '“$name”에는 Myntra에서 쓸 수 있는 공유 링크가 없습니다. 포트 포워딩과 꺼진 라인에는 공유 링크가 없습니다.';
  }

  @override
  String get panelLineSaved => '라인을 저장했습니다';

  @override
  String get panelLineDeleted => '라인을 삭제했습니다';

  @override
  String panelLineFrontedDelete(String name) {
    return 'REALITY 라인 “$name”이(가) 인식하지 못한 연결을 이 라인에 넘기고 있습니다. 먼저 그 라인의 ‘인식하지 못한 연결’을 다른 곳으로 바꾼 뒤 이 라인을 삭제하세요.';
  }

  @override
  String panelLineFrontedDisable(String name) {
    return 'REALITY 라인 “$name”이(가) 인식하지 못한 연결을 이 라인에 넘기고 있습니다. 이 라인을 끄려면 먼저 그 라인을 끄거나 ‘인식하지 못한 연결’을 다른 곳으로 바꾸세요.';
  }

  @override
  String panelLineFrontedDomain(String name, String domain) {
    return 'REALITY 라인 “$name”이(가) 이 라인에 연결을 넘기지만 위장 사이트에 $domain이(가) 없습니다. 먼저 이 도메인을 그 라인의 위장 사이트에 추가하세요.';
  }

  @override
  String get panelLineNaiveRecheck => '탭하면 다시 확인합니다.';

  @override
  String get panelLineRegionReplaces =>
      '지역을 바꾸면 다시 골라 아래의 위장 사이트와 전달 대상을 바꿉니다.';

  @override
  String get panelVisitorActive => '정상';

  @override
  String get panelVisitorPausedByYou => '직접 일시 중지함';

  @override
  String get panelVisitorOn => '사용';

  @override
  String get panelVisitorNearQuota => '데이터가 거의 소진됨';

  @override
  String get panelVisitorNearExpiry => '곧 만료';

  @override
  String get panelVisitorEnableHint =>
      '데이터 소진이나 만료로 일시 중지된 방문자는 기간을 연장하거나 사용량을 초기화하면 자동으로 다시 사용됩니다.';

  @override
  String panelVisitorUsageUnlimited(String used) {
    return '$used, 무제한';
  }

  @override
  String get panelVisitorResetDay => '월간 데이터 초기화';

  @override
  String panelVisitorNextReset(String date) {
    return '$date에 초기화';
  }

  @override
  String get panelVisitorResetDayNever => '초기화 안 함';

  @override
  String panelVisitorResetDayOption(int day) {
    return '매월 $day일';
  }

  @override
  String get panelVisitorExpiry => '종료일';

  @override
  String get panelVisitorNever => '없음';

  @override
  String get panelVisitorEndsToday => '오늘 만료';

  @override
  String get panelVisitorExit => '출구';

  @override
  String get panelVisitorExitLine => '라인과 동일(기본값)';

  @override
  String get panelVisitorExitHelp =>
      '이 방문자의 트래픽은 모든 라인에서 이 출구로 나가며 라인 자체의 출구보다 우선합니다. 일치하는 분류 규칙은 여전히 가장 먼저 적용됩니다.';

  @override
  String get panelVisitorLines => '사용 가능한 라인';

  @override
  String get panelVisitorLinesAll => '모든 라인(새 라인 포함)';

  @override
  String get panelVisitorLinesSome => '선택한 라인만';

  @override
  String get panelVisitorLinesHelp =>
      '라인을 선택하면 이 방문자는 그 라인으로만 접속할 수 있고, 공유 링크와 구독에도 그 라인만 포함됩니다.';

  @override
  String get panelVisitorLinesGone =>
      '할당된 라인이 모두 삭제되어 사용할 수 있는 라인이 없습니다. 다시 선택하거나 모든 라인으로 바꾸세요.';

  @override
  String get panelVisitorNoLines => '라인이 모두 삭제되어 연결할 수 없습니다';

  @override
  String get panelVisitorPickLine => '라인을 하나 이상 선택하세요';

  @override
  String get panelVisitorCreatedAt => '생성일';

  @override
  String get panelVisitorSubscriptions => '구독 주소';

  @override
  String get panelVisitorSubscriptionsHint =>
      '구독을 권장합니다. 앱에 한 번 추가하면 라인이 바뀌어도 자동으로 업데이트됩니다. 탭하면 복사됩니다.';

  @override
  String get panelVisitorFormatLinks => '범용(대부분의 앱)';

  @override
  String get panelVisitorFormatMyntra => 'Myntra(Naive 포함)';

  @override
  String panelVisitorOmitted(String line, String reason) {
    return '$line 제외됨: $reason';
  }

  @override
  String get panelVisitorLinks => '라인별 링크';

  @override
  String get panelVisitorLinksHint => '라인 하나만 가져올 때 사용합니다. 탭하면 복사됩니다.';

  @override
  String get panelVisitorNoLinks => '지금 사용할 수 있는 라인이 없습니다.';

  @override
  String get panelVisitorRemoteLines => '다른 서버의 라인';

  @override
  String get panelVisitorRemoteHint =>
      '다른 서버의 패널에서 이 방문자용 라인을 만들고 그 패널이 준 공유 링크를 여기에 붙여 넣으세요. 방문자의 구독에 이 서버의 라인과 함께 포함되므로 서버를 바꿔도 다시 가져올 필요가 없습니다.';

  @override
  String get panelVisitorRemoteBalanceHint =>
      'Clash Meta / mihomo 구독은 모든 라인을 「Load Balance」 그룹에 넣고 기본으로 사용합니다. 같은 웹사이트는 항상 같은 서버를 거치고, 응답하지 않는 서버는 자동으로 건너뜁니다. 범용 구독은 라인을 함께 나열할 뿐입니다.';

  @override
  String get panelVisitorRemoteEmpty => '아직 다른 서버의 라인이 없습니다.';

  @override
  String get panelVisitorRemoteAdd => '라인 추가';

  @override
  String get panelVisitorRemoteEdit => '라인 편집';

  @override
  String get panelVisitorRemoteAdded => '구독에 추가했습니다';

  @override
  String panelVisitorRemoteDeleteTip(String name) {
    return '구독에서 “$name”을(를) 뺄까요?';
  }

  @override
  String get panelVisitorRemoteDeleted => '구독에서 뺐습니다';

  @override
  String get panelVisitorRemoteLink => '공유 링크';

  @override
  String get panelVisitorRemoteLinkHelp =>
      'VLESS + REALITY, VLESS + XHTTP(TLS), Hysteria2를 지원합니다. Mintyx 패널이 만드는 세 가지 라인입니다. 편집할 때 비워 두면 현재 링크가 유지됩니다.';

  @override
  String get panelVisitorRemoteLinkRequired =>
      '다른 서버가 이 방문자용으로 만든 공유 링크를 붙여 넣으세요';

  @override
  String get panelVisitorRemoteNameHelp => '이름을 비워 두면 링크의 # 뒤 메모를 사용합니다.';

  @override
  String get panelVisitorResetTraffic => '사용량 초기화';

  @override
  String panelVisitorResetTip(String name) {
    return '“$name”의 사용량을 0으로 초기화할까요?';
  }

  @override
  String get panelVisitorResetDone => '사용량을 초기화했습니다';

  @override
  String get panelVisitorRotate => '키 교체';

  @override
  String panelVisitorRotateTitle(String name) {
    return '“$name”의 키를 교체할까요?';
  }

  @override
  String get panelVisitorRotateTip =>
      '현재 공유 링크와 구독 주소는 즉시 작동하지 않게 되며 상대방은 새 것을 다시 가져와야 합니다. 기기를 잃어버렸거나 링크가 유출되었을 때 사용하세요.';

  @override
  String get panelVisitorRotateDone => '키를 교체했습니다. 새 링크를 보내 주세요';

  @override
  String panelVisitorDeleteTip(String name) {
    return '방문자 “$name”을(를) 삭제할까요? 해당 기기는 더 이상 연결할 수 없습니다.';
  }

  @override
  String get panelVisitorDeleted => '방문자를 삭제했습니다';

  @override
  String get panelVisitorNew => '새 방문자';

  @override
  String get panelVisitorEdit => '방문자 편집';

  @override
  String get panelVisitorCreateDone => '방문자를 만들었습니다';

  @override
  String get panelVisitorSaved => '저장했습니다';

  @override
  String get panelVisitorNameHint => '예: 엄마 휴대폰';

  @override
  String get panelVisitorQuotaGb => '데이터 한도(GB)';

  @override
  String get panelVisitorUnlimited => '무제한';

  @override
  String get panelVisitorQuotaHelp => '비워 두거나 0이면 무제한입니다. 다 쓰면 자동으로 일시 중지됩니다.';

  @override
  String get panelVisitorResetDayHelp =>
      '이날 0시(패널 설정의 시간대 기준)에 사용량이 0으로 돌아가고, 다 써서 일시 중지된 방문자는 다시 사용됩니다. 이날이 없는 달은 말일에 초기화됩니다.';

  @override
  String get panelVisitorExpiryHelp =>
      '형식은 YYYY-MM-DD입니다. 이날이 끝나면 자동으로 일시 중지되며, 비워 두면 만료되지 않습니다.';

  @override
  String get panelVisitorExpiryInvalid => '날짜를 YYYY-MM-DD 형식으로 입력하세요';

  @override
  String get panelVisitorExpiryPast => '이미 지난 날짜입니다';

  @override
  String get panelVisitorClearExpiry => '만료 없음으로 설정';

  @override
  String get panelVisitorQuickExpiry => '빠른 선택';

  @override
  String get panelVisitorIn30Days => '30일 후';

  @override
  String get panelVisitorIn1Year => '1년 후';

  @override
  String get panelVisitorCredentials => 'UUID 및 Hysteria2 비밀번호(다른 패널에서 옮겨 올 때)';

  @override
  String get panelVisitorSecretHelpNew =>
      'UUID를 비워 두면 무작위로 생성됩니다. 다른 패널에서 옮겨 온다면 기존 UUID를 입력하세요. 기기의 링크와 구독을 그대로 쓸 수 있습니다.';

  @override
  String get panelVisitorSecretHelpEdit =>
      'UUID를 비워 두면 그대로 유지됩니다. 새 UUID로 바꾸면 이 방문자의 기존 링크와 구독은 작동하지 않습니다.';

  @override
  String get panelVisitorSecretInvalid =>
      'UUID를 입력하세요(예: b831381d-6324-4d53-ad4f-8cda48b30811)';

  @override
  String get panelVisitorRandom => '무작위';

  @override
  String get panelVisitorHy2Secret => 'Hysteria2 비밀번호';

  @override
  String get panelVisitorHy2SecretHelp =>
      'Hysteria2 비밀번호를 비워 두면 UUID가 비밀번호가 됩니다. 이전 패널에서 Hysteria2에 별도 비밀번호를 설정했다면 여기에 입력하세요.';

  @override
  String get panelVisitorHy2SecretHelpSet =>
      'Hysteria2 비밀번호가 별도로 설정되어 있습니다. 비워 두면 그대로 유지됩니다.';

  @override
  String get panelVisitorHy2SecretInvalid =>
      'Hysteria2 비밀번호는 최대 128자이며 공백을 넣을 수 없습니다';

  @override
  String get panelVisitorHy2SecretRemove => '별도 비밀번호를 지우고 UUID 사용';

  @override
  String panelVisitorExitNote(String name) {
    return '→ 출구 $name';
  }

  @override
  String panelVisitorLinesNote(String names) {
    return '사용 가능한 라인: $names';
  }

  @override
  String panelVisitorEndedOn(String date) {
    return '$date에 만료됨';
  }

  @override
  String get panelVisitorAppsTitle => '아직 클라이언트 앱이 없나요?';

  @override
  String get panelVisitorAppsHint =>
      '기기의 시스템을 고르고 위 앱 중 하나(최신 버전)를 설치한 뒤, 맞는 구독 주소를 가져오세요.';

  @override
  String get panelVisitorAppsAndroid => '안드로이드';

  @override
  String panelVisitorAppsUse(String format) {
    return '“$format” 구독 주소를 가져오기';
  }

  @override
  String get panelVisitorAppsGuide => '다운로드 위치와 가져오는 방법은 안내서를 보세요';

  @override
  String panelVisitorDeleteProfilesTip(String names) {
    return '이 기기의 서버에서 “$names”도 삭제할까요? 이 방문자의 키를 사용했기 때문에 더 이상 연결할 수 없습니다.';
  }

  @override
  String get panelVisitorRotateDoneHere =>
      '키를 교체했고 이 기기의 프로필도 새 키를 사용합니다. 새 링크를 보내 주세요';

  @override
  String get panelVisitorRotateDoneStale =>
      '키를 교체했지만 이 기기의 프로필은 아직 이전 키를 사용합니다. 업데이트하거나 삭제 후 다시 가져오세요';

  @override
  String get panelVisitorRemoteNameHelpEdit =>
      '이름을 비우면 새 링크를 붙였을 때는 # 뒤의 메모를 쓰고, 붙이지 않았으면 “VLESS 198.51.100.8”처럼 프로토콜과 주소가 됩니다.';

  @override
  String get panelVisitorQuotaInvalid =>
      '데이터 한도는 GB 단위 숫자로, 천 단위 구분 기호 없이 입력하세요';

  @override
  String get panelExitList => '출구';

  @override
  String get panelExitAdd => '출구 추가';

  @override
  String get panelExitMeasure => '지연 시간 측정';

  @override
  String get panelExitEmpty =>
      '아직 출구가 없습니다. 다른 서버의 공유 링크를 붙여 넣어 추가한 뒤 라인에 지정하세요.';

  @override
  String get panelExitShareLink => '공유 링크';

  @override
  String get panelExitKindFreedom => '이 서버';

  @override
  String get panelExitAnyInterface => '기본 경로';

  @override
  String get panelExitLatencyUdp => 'UDP라 측정 안 함';

  @override
  String get panelExitLatencyLocal => '로컬';

  @override
  String get panelExitLatencyInner => '이전 홉 경유';

  @override
  String get panelExitLatencyFailed => '연결 안 됨';

  @override
  String get panelExitLatencyMeasuring => '측정 중';

  @override
  String panelExitLatencyRtt(int ms) {
    return '이 서버에서의 TCP 핸드셰이크: $ms ms';
  }

  @override
  String get panelExitLatencyLocalHelp => '이 서버에서 바로 나가므로 측정할 것이 없습니다.';

  @override
  String get panelExitLatencyInnerHelp =>
      '이 출구는 다른 출구 뒤에서만 쓰이고 이 서버가 직접 연결하지 않으므로 측정하지 않습니다.';

  @override
  String panelExitLatencyError(String error) {
    return '연결 안 됨: $error';
  }

  @override
  String get panelExitDuplicate => '복제';

  @override
  String get panelExitDuplicateHelp =>
      '같은 서버를 마지막 홉과 중간 홉으로 함께 쓰려면 복제해서 각각 연결하세요.';

  @override
  String panelExitDuplicated(String name) {
    return '“$name”(으)로 복제했습니다';
  }

  @override
  String get panelExitCreated => '출구를 추가했습니다. 라인에 지정하면 사용됩니다';

  @override
  String get panelExitDelete => '출구 삭제';

  @override
  String panelExitDeleteTip(String name) {
    return '출구 “$name”을(를) 삭제할까요? 저장된 설정도 함께 지워지며, 다시 쓰려면 새로 추가해야 합니다.';
  }

  @override
  String get panelExitDeleted => '출구를 삭제했습니다';

  @override
  String get panelExitInUse => '이 출구는 아직 사용 중입니다';

  @override
  String get panelExitUnlinkTip =>
      '그래도 삭제하면 이 출구를 쓰는 라인과 출구는 바로 인터넷으로 나가고, 방문자는 라인의 출구를 따르며, 기본 출구는 직접 연결로 돌아가고, 이 출구로 보내던 분류 규칙은 꺼집니다.';

  @override
  String get panelExitDeleteAnyway => '삭제하고 연결 해제';

  @override
  String panelExitEditTitle(String name) {
    return '출구: $name';
  }

  @override
  String get panelExitKind => '종류';

  @override
  String get panelExitLinkHelp =>
      'vless, trojan, hysteria2, ss, socks, wireguard 링크를 쓸 수 있고 WireGuard 설정 파일 전체를 붙여 넣어도 됩니다. 인증 정보는 서버에만 저장되며 다시 표시되지 않습니다.';

  @override
  String get panelExitLinkKeep => '비워 두면 현재 링크를 유지하고, 새 링크를 붙여 넣으면 교체됩니다.';

  @override
  String get panelExitLinkRequired => '출구 서버의 공유 링크를 붙여 넣으세요';

  @override
  String get panelExitPreview => '패널이 읽은 내용';

  @override
  String get panelExitNameHelp => '비워 두면 링크의 # 뒤 메모를 쓰고, 없으면 자동으로 이름을 붙입니다.';

  @override
  String get panelExitRegion => '지역';

  @override
  String get panelExitRegionNone => '지정 안 함';

  @override
  String get panelExitSecurity => '암호화';

  @override
  String get panelExitSecurityNone => '없음';

  @override
  String get panelExitPinned => '인증서 고정됨';

  @override
  String get panelExitPlaintext =>
      '이 서버와 출구 사이의 트래픽은 암호화되지 않습니다. 같은 사설 네트워크 안에서만 쓰세요.';

  @override
  String get panelExitUdp =>
      'UDP(Hysteria2, WireGuard)로 연결합니다. 앞에 다른 홉이 있으면 그 홉이 UDP를 전달할 수 있어야 합니다.';

  @override
  String get panelExitWithPsk => '사전 공유 키 사용';

  @override
  String get panelExitWgPasteHint =>
      'WireGuard 설정 파일([Interface]로 시작)이 있다면 ‘공유 링크’로 바꿔 파일 전체를 붙여 넣는 편이 쉽습니다.';

  @override
  String get panelExitWgEndpoint => '서버(Endpoint)';

  @override
  String get panelExitWgEndpointHelp =>
      'IP를 쓰는 것이 가장 좋습니다. 도메인은 저장할 때 IP로 바꿔 저장합니다. Xray가 시작하면서 직접 풀게 두면 WARP에 연결되지 않을 때가 있습니다.';

  @override
  String get panelExitWgEndpointRequired => '호스트:포트를 입력하세요';

  @override
  String get panelExitWgPeerPublicKey => '서버 공개 키(PublicKey)';

  @override
  String get panelExitWgKeyRequired => '키를 입력하세요';

  @override
  String get panelExitWgPrivateKey => '개인 키(PrivateKey)';

  @override
  String get panelExitWgPrivateKeyHelp => '키는 서버에만 저장되며 다시 표시되지 않습니다.';

  @override
  String get panelExitWgPrivateKeyKeep => '비워 두면 현재 개인 키를 유지합니다.';

  @override
  String get panelExitWgAddresses => '인터페이스 주소(Address)';

  @override
  String get panelExitWgAddressesHelp =>
      '여러 주소는 쉼표로 구분합니다(예: 172.16.0.2/32). IPv4만 써도 됩니다.';

  @override
  String get panelExitWgAddressesRequired => '주소를 하나 이상 입력하세요';

  @override
  String get panelExitWgReserved => 'Reserved';

  @override
  String get panelExitWgReservedHelp =>
      'Reserved는 Cloudflare WARP에 필요합니다. 숫자 세 개나 WARP의 client_id를 넣고, 다른 서버에서는 비워 두세요.';

  @override
  String get panelExitWgReservedBad => '0~255 사이의 숫자 세 개를 입력하세요(예: 12,34,56)';

  @override
  String get panelExitWgMtuRange => 'MTU는 576~9000이며, 비워 두면 1420을 씁니다';

  @override
  String get panelExitWgKeepAlive => '킵얼라이브(초)';

  @override
  String get panelExitWgKeepAliveRange => '킵얼라이브는 0~65535초이며, 비워 두면 보내지 않습니다';

  @override
  String get panelExitWgPreSharedKey => '사전 공유 키(PresharedKey)';

  @override
  String get panelExitWgPskKeep => '설정됨. 비워 두면 유지';

  @override
  String get panelExitWgRemovePsk => '사전 공유 키 제거';

  @override
  String get panelExitFreedomHelp =>
      '다른 서버를 거치지 않고 이 서버의 다른 네트워크 인터페이스나 주소(여기에 설치한 WARP 인터페이스 등)로 나갑니다.';

  @override
  String get panelExitFreedomInterface => '인터페이스';

  @override
  String get panelExitFreedomInterfaceHelp =>
      'warp0, wg0 같은 인터페이스 이름입니다. 비워 두면 기본 경로를 씁니다. 출발지 주소는 이 서버의 어떤 IP로 보낼지 정하며, 비워 두면 자동으로 고릅니다.';

  @override
  String get panelExitFreedomSendThrough => '출발지 주소';

  @override
  String get panelExitFreedomDomainStrategy => '이름 확인';

  @override
  String get panelExitFreedomDomainStrategyHelp =>
      '예를 들어 UseIPv4는 이 서버에서 먼저 이름을 IPv4로 풀고 연결합니다. ‘외부 연결은 IPv4만 사용’이 켜져 있으면 기본값은 ForceIPv4입니다.';

  @override
  String get panelExitFreedomStrategyDefault => '기본값(AsIs)';

  @override
  String get panelExitTcpTitle => 'TCP 조정(선택)';

  @override
  String get panelExitTcpHelp =>
      '이 서버가 출구에 직접 연결할 때만 적용되고, 체인의 뒤쪽 홉일 때는 적용되지 않습니다. 잘 모르겠다면 그대로 두세요.';

  @override
  String get panelExitTcpFastOpen => 'TCP Fast Open';

  @override
  String get panelExitTcpKeepAliveIdle => '킵얼라이브 유휴 시간(초)';

  @override
  String get panelExitTcpKeepAliveInterval => '킵얼라이브 간격(초)';

  @override
  String get panelExitTcpSystem => '시스템 기본값';

  @override
  String get panelExitTcpKeepAliveRange =>
      '킵얼라이브는 1~32767초이며, 비워 두면 시스템 설정을 씁니다';

  @override
  String get panelExitTcpCongestion => '혼잡 제어';

  @override
  String get panelExitTcpCongestionHelp =>
      'bbr는 커널 지원이 필요합니다. 선택한 알고리즘이 커널에 없으면 이 출구로의 연결이 모두 실패합니다.';

  @override
  String get panelExitRoutingLines => '라인이 나가는 곳';

  @override
  String get panelExitRoutingLinesHelp =>
      '각 라인의 트래픽은 여기서 고른 출구로 나간 뒤 그 출구의 다음 홉을 거치며, 바로 나가는 홉에서 끝납니다.';

  @override
  String get panelExitRoutingNext => '다음 홉';

  @override
  String get panelExitRoutingNextHelp =>
      '다음 홉이 있는 출구는 트래픽을 그 홉으로 넘기므로, 라인 하나가 출구를 최대 네 개까지 거칠 수 있습니다.';

  @override
  String get panelExitRoutingDirect => '바로 인터넷으로';

  @override
  String get panelExitRoutingPending => '적용 안 됨';

  @override
  String panelExitRoutingApply(int count) {
    return '변경 적용($count)';
  }

  @override
  String get panelExitRoutingApplyHint =>
      '적용하면 Xray가 한 번 재시작되어, 사용 중인 연결이 끊겼다가 다시 연결됩니다.';

  @override
  String get panelExitRoutingApplied => '적용했습니다. Xray가 새 경로로 재시작했습니다';

  @override
  String get panelExitRoutingDiscard => '변경 취소';

  @override
  String panelExitRoutingLoop(String path) {
    return '이렇게 연결하면 고리가 생깁니다: $path';
  }

  @override
  String panelExitRoutingTooLong(int count) {
    return '라인 하나는 출구를 최대 $count개까지 거칠 수 있습니다';
  }

  @override
  String get panelExitRoutingLeaveTip =>
      '경로 변경이 아직 적용되지 않았습니다. 적용하면 Xray가 한 번 재시작되어, 사용 중인 연결이 끊겼다가 다시 연결됩니다.';

  @override
  String get panelExitSaved => '출구를 저장했습니다';

  @override
  String get panelExitTcpFastOpenHelp =>
      'TCP Fast Open은 연결할 때 왕복을 한 번 줄입니다. 출구 서버에서도 켜져 있어야 효과가 있습니다.';

  @override
  String get panelExitTcpKeepAliveHelp =>
      '킵얼라이브: 연결이 얼마나 유휴 상태이면 보내기 시작하고, 그 뒤 얼마 간격으로 보낼지 정합니다. 비워 두면 시스템 설정을 씁니다.';

  @override
  String get panelExitSendRtt => '방문자까지의 거리 알려 주기';

  @override
  String get panelExitSendRttHelp =>
      '출구가 자신의 서버이고, 이 서버가 직접 연결하며, 방문자가 거기서 웹사이트로 나갈 때만 작동합니다. 그 서버의 라인에도 “웹사이트에 방문자의 실제 지연 시간 보여 주기”를 켜야 합니다. REALITY와 Naive 라인으로 들어온 방문자에게만 적용되고, 다른 라인의 방문자는 그대로입니다.';

  @override
  String get panelExitRoutingLive => '라인 트래픽이 지나가는 중';

  @override
  String get panelExitRoutingIdle => '지나가는 라인 없음';

  @override
  String panelExitRoutingBroken(String names) {
    return '연결 안 되는 출구: $names';
  }

  @override
  String get panelRuleAdd => '규칙 추가';

  @override
  String get panelRuleNew => '새 분류 규칙';

  @override
  String get panelRuleEdit => '분류 규칙 편집';

  @override
  String get panelRuleEmpty => '아직 규칙이 없습니다. 트래픽은 방문자와 라인의 출구를 따릅니다.';

  @override
  String get panelRuleOrderTip =>
      '위에서부터 조건을 모두 만족하는 첫 번째 규칙이 적용됩니다. 패널 설정의 트래픽 차단(중국 본토, BitTorrent, IPv6)과 사설망 차단은 항상 먼저 적용됩니다.';

  @override
  String get panelRuleAnyVisitor => '모든 방문자';

  @override
  String get panelRuleAnyLine => '모든 라인';

  @override
  String get panelRuleVisitorsGone => '지정한 방문자가 모두 삭제되어 이 규칙은 아무에게도 적용되지 않습니다';

  @override
  String get panelRuleLinesGone => '지정한 라인이 모두 삭제되어 이 규칙은 아무것에도 적용되지 않습니다';

  @override
  String panelRuleViaLines(String names) {
    return '$names 경유';
  }

  @override
  String panelRuleFrom(String list) {
    return '$list에서';
  }

  @override
  String get panelRuleListSeparator => ', ';

  @override
  String get panelRuleDirect => '직접';

  @override
  String get panelRuleBlock => '차단';

  @override
  String panelRuleToExit(String name) {
    return '출구 $name';
  }

  @override
  String panelRuleDeleteTip(String name) {
    return '규칙 \'$name\'을(를) 삭제할까요? 이 규칙에 해당하던 트래픽은 뒤의 규칙이 처리합니다.';
  }

  @override
  String get panelRuleFallbackTitle => '규칙에 해당하지 않는 트래픽';

  @override
  String get panelRuleFallback => '기본 출구';

  @override
  String get panelRuleFallbackDirect => '이 서버에서 직접';

  @override
  String get panelRuleFallbackTip =>
      '자체 출구가 있는 방문자는 그 출구로, 출구에 연결된 라인은 그 출구로 나갑니다. 나머지는 기본 출구로 나갑니다.';

  @override
  String get panelRuleEnabled => '사용';

  @override
  String get panelRuleVisitors => '대상 방문자';

  @override
  String get panelRuleLines => '들어오는 라인';

  @override
  String get panelRuleChosen => '지정';

  @override
  String get panelRulePickVisitor => '방문자를 하나 이상 선택하세요';

  @override
  String get panelRulePickLine => '라인을 하나 이상 선택하세요';

  @override
  String get panelRuleDomains => '대상 도메인';

  @override
  String get panelRuleDomainsTip =>
      '한 줄에 하나씩. geosite:openai는 도메인 목록, domain:example.com은 하위 도메인 포함, full:api.example.com은 그 이름만 일치하며, regexp: 뒤에는 정규식을 씁니다. 도메인만 쓰면 domain:과 같습니다.';

  @override
  String get panelRuleIps => '대상 IP';

  @override
  String get panelRuleIpsTip =>
      '한 줄에 하나씩: IP, 203.0.113.0/24 같은 대역, 또는 geoip:telegram 같은 목록.';

  @override
  String get panelRuleSources => '출발지 IP';

  @override
  String get panelRuleSourcesTip =>
      '방문자가 접속하는 주소나 대역을 한 줄에 하나씩. Naive 라인에서는 출발지가 항상 이 서버이므로 일치하지 않습니다.';

  @override
  String get panelRuleNetwork => '전송';

  @override
  String get panelRuleNetworkAny => '모두';

  @override
  String get panelRuleNetworkBoth => 'TCP 및 UDP';

  @override
  String get panelRuleProtocols => '프로토콜';

  @override
  String get panelRuleProtocolsTip => 'Xray가 스니핑한 프로토콜로 일치 여부를 판단합니다.';

  @override
  String get panelRuleSendTo => '보낼 곳';

  @override
  String get panelRuleChooseExit => '출구 선택';

  @override
  String get panelRulePickExit => '출구를 선택하세요';

  @override
  String get panelRuleNoExits => '아직 출구가 없습니다. 먼저 \'출구와 경로\'에서 추가하세요.';

  @override
  String get panelRuleNeedCondition =>
      '조건을 하나 이상 설정하세요. 나머지 트래픽을 모두 한 출구로 보내려면 규칙 페이지의 기본 출구를 사용하세요.';

  @override
  String get panelRuleChooseVisitors => '방문자 선택';

  @override
  String get panelRuleChooseLines => '라인 선택';

  @override
  String get panelRuleNameTip => '내가 알아보기 위한 이름입니다. 예: \'AI 사이트는 미국 경유\'.';

  @override
  String get panelRuleChecked =>
      '저장하기 전에 Xray가 규칙을 검사하며, 통과하지 못한 규칙은 저장되지 않습니다.';

  @override
  String get panelReachCheckNow => '지금 검사';

  @override
  String get panelReachChecking => '여러 곳에서 확인하는 중입니다. 30초 정도 걸립니다…';

  @override
  String get panelReachChecked => '검사를 마쳤습니다';

  @override
  String get panelReachCheckTooSoon => '연결성 검사가 일시적으로 제한되었습니다. 잠시 후 다시 시도하세요.';

  @override
  String get panelReachCheckBusy =>
      '지금은 검사할 수 없습니다. 이미 한 회차가 진행 중이거나 아직 검사할 라인이 없습니다';

  @override
  String get panelReachOff =>
      '아직 켜져 있지 않습니다. 켜면 패널이 중국 본토 네트워크에서 이 서버에 계속 접속할 수 있는지 정기적으로 검사하고, 차단되면 이메일로 알려 줍니다.';

  @override
  String get panelReachNoHost =>
      '아직 검사할 서버 주소가 없습니다. \'패널 설정\'에서 공개 주소를 입력하세요.';

  @override
  String get panelReachNoLines => '켜진 라인이 없어 아직 검사할 것이 없습니다.';

  @override
  String get panelReachErrorRateLimited =>
      'Globalping 무료 한도를 다 써서 지난 회차가 실행되지 않았습니다. 한도가 돌아오면 자동으로 다시 시도합니다. 라인이 차단되었다는 뜻은 아닙니다.';

  @override
  String get panelReachErrorTooManyLines =>
      '라인이 너무 많아 한 회차에 모두 검사하지 못해 이번에는 일부 라인을 검사하지 않았습니다.';

  @override
  String get panelReachErrorProbeFailed =>
      '지난 회차를 끝내지 못했으며 다음 회차에 다시 시도합니다. 라인이 차단되었다는 뜻은 아닙니다.';

  @override
  String get panelReachAlertError =>
      '알림 이메일을 보내지 못했으며 다음 회차에 다시 보냅니다. \'정기 검사 및 이메일 알림\'에서 메일 서버를 확인하세요.';

  @override
  String get panelReachIpOnly => 'IP만 검사';

  @override
  String get panelReachVerdictOk => '정상';

  @override
  String get panelReachVerdictPortBlocked => '포트 차단 의심';

  @override
  String get panelReachVerdictIpBlocked => 'IP 차단 의심';

  @override
  String get panelReachVerdictDown => '라인 불통';

  @override
  String get panelReachVerdictUnknown => '아직 판단할 수 없음';

  @override
  String get panelReachNotChecked => '아직 검사하지 않았습니다.';

  @override
  String get panelReachAdvicePortBlocked =>
      '중국 본토에서는 이 포트에 접속할 수 없지만 다른 지역에서는 됩니다. 먼저 라인의 포트를 바꿔 보세요. 바꾼 포트도 곧 막힌다면 IP 자체가 차단되었을 가능성이 큽니다.';

  @override
  String get panelReachAdviceIpBlocked =>
      '중국 본토에서는 이 서버에 전혀 접속할 수 없지만 다른 지역에서는 됩니다. 포트를 바꿔도 소용없으니 서비스 업체에 새 IP 주소를 요청하세요.';

  @override
  String get panelReachAdviceDown =>
      '다른 지역에서도 접속할 수 없으므로 차단이 아니라 서버나 Xray가 실행되고 있지 않을 가능성이 큽니다. 먼저 엔진 상태와 서버 방화벽을 확인하세요.';

  @override
  String get panelReachAdviceUnknown =>
      '지난 회차에서 충분한 데이터를 얻지 못했습니다. 다음 회차에서 판단될 것입니다.';

  @override
  String panelReachPending(String result) {
    return '최근 회차 결과는 \'$result\'였습니다. 이후 회차에서도 같아야 결론이 나므로 아직은 할 일이 없습니다.';
  }

  @override
  String get panelReachIpOnlyHint =>
      '이 라인은 UDP를 사용하며 탐지 지점은 UDP 포트를 검사할 수 없습니다. 서버 IP에 닿는지만 알 수 있고 포트 차단 여부는 확인할 수 없습니다.';

  @override
  String panelReachProbes(int cn, int cnTotal, int ctl, int ctlTotal) {
    return '본토 탐지 지점 $cn/$cnTotal, 다른 지역 $ctl/$ctlTotal 접속 성공';
  }

  @override
  String panelReachSince(String time) {
    return '$time부터';
  }

  @override
  String get panelReachLastCheck => '마지막 검사';

  @override
  String get panelReachNextCheck => '다음 검사';

  @override
  String get panelReachNever => '없음';

  @override
  String get panelReachSettings => '정기 검사 및 이메일 알림';

  @override
  String panelReachEvery(int minutes) {
    return '$minutes분마다';
  }

  @override
  String get panelReachScheduleOff => '꺼짐';

  @override
  String get panelReachEnabled => '정기적으로 검사';

  @override
  String get panelReachDisclosure =>
      '검사는 공개 네트워크 측정 서비스인 Globalping을 통해 이루어집니다. 켜면 패널이 서버 주소와 라인 포트를 Globalping에 보내며 Globalping은 이를 볼 수 있습니다. 그 밖에 패널은 아래에 입력한 메일 서버에만 접속하며, 다른 제3자나 Mintyx 프로젝트가 운영하는 서버는 거치지 않습니다.';

  @override
  String get panelReachInterval => '검사 간격(분)';

  @override
  String get panelReachIntervalHelp =>
      '10~1440 사이이며 기본값은 30입니다. 무료 한도가 제한되어 있어 라인이 많으면 실제 간격이 자동으로 늘어납니다.';

  @override
  String get panelReachConfirm => '알림 전 연속 회차';

  @override
  String get panelReachConfirmHelp =>
      '기본값은 2회로, 일시적인 네트워크 흔들림으로 잘못된 알림이 가지 않게 합니다. 복구에도 같은 횟수가 필요해 상태가 오락가락하는 라인 때문에 매번 메일이 오지는 않습니다.';

  @override
  String panelReachRange(String label, int min, int max) {
    return '$label은(는) $min~$max 사이여야 합니다';
  }

  @override
  String get panelReachMail => '이메일 알림';

  @override
  String get panelReachMailHelp =>
      '메일은 본인의 메일함에서 보냅니다. 메일을 받지 않으려면 메일 서버를 비워 두세요. 결과는 이 페이지에서 계속 볼 수 있습니다. 계정은 보통 전체 이메일 주소이며, 로그인이 필요 없는 서버라면 비워 둡니다. 많은 메일 서비스는 로그인 비밀번호가 아니라 따로 만든 앱 비밀번호가 필요합니다. 받는 주소가 여러 개면 쉼표로 구분하세요.';

  @override
  String get panelReachSmtpHost => '메일 서버(SMTP)';

  @override
  String get panelReachSecurity => '암호화';

  @override
  String get panelReachSecurityStarttls => 'STARTTLS(보통 포트 587)';

  @override
  String get panelReachSecurityTls => 'SSL/TLS(보통 포트 465)';

  @override
  String get panelReachSecurityNone => '없음(로그인이 필요 없는 서버만)';

  @override
  String get panelReachUsername => '메일 계정';

  @override
  String get panelReachPassword => '비밀번호 또는 앱 비밀번호';

  @override
  String get panelReachPasswordKeep => '저장됨. 비워 두면 유지됩니다';

  @override
  String get panelReachFrom => '보내는 주소';

  @override
  String get panelReachTo => '알림 받을 주소';

  @override
  String get panelReachNoneSignIn =>
      '로그인하려면 암호화가 필요합니다. STARTTLS 또는 SSL/TLS를 고르거나 메일 계정을 비워 두세요.';

  @override
  String get panelReachPasswordAgain => '메일 서버나 계정을 바꿨다면 비밀번호를 다시 입력하세요';

  @override
  String get panelReachTest => '테스트 메일 보내기';

  @override
  String get panelReachTestSent => '테스트 메일을 보냈습니다. 받은편지함과 스팸함도 확인하세요.';

  @override
  String panelReachTestFailed(String error) {
    return '보내지 못했습니다. 메일 서버의 응답: $error';
  }

  @override
  String panelAttackSubtitle(int days) {
    return '누가 서버를 스캔하고 비밀번호를 추측하며 라인을 탐지하는지 보여 줍니다. 출처는 마지막으로 나타난 뒤 $days일 동안 남습니다.';
  }

  @override
  String get panelAttackClear => '기록 지우기';

  @override
  String panelAttackClearConfirm(int count) {
    return '공격 기록을 모두 지울까요? 기록된 출처 $count개와 그 기록이 삭제되며 지금부터 다시 기록합니다.';
  }

  @override
  String get panelAttackCleared => '지웠습니다';

  @override
  String get panelAttackSshUnavailable =>
      '이 서버에는 systemd 저널이 없어 SSH 로그인 시도를 읽을 수 없습니다. 라인에 대한 탐지만 표시됩니다.';

  @override
  String get panelAttackSshError => '지난번에 SSH 로그를 읽지 못했습니다. 패널이 지금부터 다시 읽습니다.';

  @override
  String get panelAttackEmpty =>
      '아직 기록된 공격이 없습니다. 인터넷에 공개된 서버는 보통 몇 분 안에 스캔됩니다.';

  @override
  String get panelAttackEmptyStarting => '로그를 읽는 중입니다. 잠시만 기다려 주세요…';

  @override
  String get panelAttackStatHits => '공격 횟수';

  @override
  String get panelAttackStatSources => '출처 IP';

  @override
  String get panelAttackKinds => '공격 유형';

  @override
  String get panelAttackKindSshLogin => 'SSH 비밀번호 대입';

  @override
  String get panelAttackKindSshInvalidUser => 'SSH 사용자 이름 추측';

  @override
  String get panelAttackKindSshScan => 'SSH 스캔';

  @override
  String get panelAttackKindLineProbe => '라인 탐지';

  @override
  String get panelAttackKindLineBadAuth => '잘못된 라인 자격 증명';

  @override
  String get panelAttackKindSshLoginDesc => 'root처럼 실제로 있는 계정에 반복해서 로그인 시도';

  @override
  String get panelAttackKindSshInvalidUserDesc =>
      'admin, test처럼 서버에 없는 이름으로 시도';

  @override
  String get panelAttackKindSshScanDesc => 'SSH 포트에 접속만 하고 로그인 시도 없이 끊음';

  @override
  String get panelAttackKindLineProbeDesc =>
      '라인 포트에 닿았지만 핸드셰이크가 틀림. 스캐너나 능동 탐지';

  @override
  String get panelAttackKindLineBadAuthDesc =>
      '프로토콜은 맞지만 키가 틀림. 사용 중지된 방문자의 기기일 수도 있음';

  @override
  String panelAttackIps(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'IP $countString개';
  }

  @override
  String panelAttackHits(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString회';
  }

  @override
  String panelAttackTrend(int days) {
    return '최근 $days일';
  }

  @override
  String get panelAttackTrendUtc => 'UTC 날짜 기준 집계';

  @override
  String get panelAttackOrigins => '어디에서 왔는지';

  @override
  String get panelAttackOriginsOff =>
      '출처 조회가 꺼져 있어 IP 주소만 있고 국가, 네트워크, 신고 연락처는 없습니다. 이 페이지 맨 아래에서 켤 수 있습니다.';

  @override
  String panelAttackOriginsPaused(String time) {
    return '조회가 너무 많아 등록 기관이 기다리라고 했습니다. $time 이후에 계속합니다.';
  }

  @override
  String panelAttackOriginsError(String error) {
    return '지난 조회에 실패했습니다: $error';
  }

  @override
  String get panelAttackOriginsWorking => '출처를 조회하는 중입니다. 잠시 후 다시 확인하세요.';

  @override
  String get panelAttackOriginsNone => '어떤 출처에서도 정보를 찾지 못했습니다.';

  @override
  String get panelAttackCountries => '국가 또는 지역별';

  @override
  String get panelAttackNetworks => '공격이 가장 많은 네트워크';

  @override
  String get panelAttackNoAbuse => '등록된 신고 연락처 없음';

  @override
  String get panelAttackCopyEmail => '신고 이메일 복사';

  @override
  String panelAttackOriginsNote(int done, int pending) {
    return '출처 $done개 조회 완료, $pending개 대기 중. 국가는 IP 대역이 등록된 곳으로, 기기가 실제로 있는 곳과 다를 수 있습니다.';
  }

  @override
  String get panelAttackSources => '출처';

  @override
  String get panelAttackFilterKind => '공격 유형으로 거르기';

  @override
  String get panelAttackFilterAll => '모든 유형';

  @override
  String get panelAttackClearFilters => '필터 지우기';

  @override
  String get panelAttackEmptyFiltered => '조건에 맞는 출처가 없습니다';

  @override
  String get panelAttackLookupFailed => '찾지 못함';

  @override
  String get panelAttackLookupPending => '조회 대기 중';

  @override
  String panelAttackLastSeen(String time) {
    return '마지막 확인 $time';
  }

  @override
  String get panelAttackLoadMore => '더 불러오기';

  @override
  String panelAttackShown(int count) {
    return '출처 $count개';
  }

  @override
  String get panelAttackFirstSeen => '처음 확인';

  @override
  String get panelAttackLastSeenTitle => '마지막 확인';

  @override
  String get panelAttackDid => '한 일';

  @override
  String get panelAttackOrigin => '출처 정보';

  @override
  String get panelAttackCountry => '국가 또는 지역';

  @override
  String get panelAttackNetwork => '네트워크';

  @override
  String get panelAttackNetRange => '주소 범위';

  @override
  String get panelAttackRegistry => '등록 기관';

  @override
  String get panelAttackAbuseContact => '신고 연락처';

  @override
  String get panelAttackReport => '신고 메일';

  @override
  String get panelAttackReportIntro =>
      '출처 네트워크 운영자에게 보내는 신고 메일입니다. 남용 신고 부서는 영어를 읽으므로 영어로 작성됩니다. 패널은 메일을 보내지 않으니 본인의 메일함에서 보내세요.';

  @override
  String get panelAttackReportNoAddress =>
      '이 주소 범위에는 등록된 신고 연락처가 없거나 아직 조회되지 않았습니다. 나중에 다시 시도하거나 해당 네트워크의 웹사이트에서 abuse 연락처를 찾아보세요.';

  @override
  String get panelAttackReportLookupOff =>
      '출처 조회가 꺼져 있어 보낼 곳을 알 수 없습니다. 공격 기록 페이지에서 켜면 네트워크의 신고 연락처가 여기에 채워집니다.';

  @override
  String get panelAttackReportTo => '받는 사람';

  @override
  String get panelAttackReportSubject => '제목';

  @override
  String get panelAttackReportBody => '본문';

  @override
  String get panelAttackReportHint =>
      'Gmail 같은 웹메일이라면 받는 사람, 제목, 본문을 하나씩 복사해 붙여 넣으세요. 보내면 상대방이 서버 IP와 내 이메일 주소를 보게 됩니다.';

  @override
  String get panelAttackReportCopyAll => '모두 복사';

  @override
  String get panelAttackReportOpenMail => '메일 앱에서 열기';

  @override
  String get panelAttackLookupTitle => '출처 조회';

  @override
  String get panelAttackLookup => '공격 출처의 위치와 신고 연락처 조회';

  @override
  String get panelAttackLookupDisclosure =>
      '공격 기록은 이 서버 자체의 로그에서 읽으며 네트워크에 접속하지 않습니다. 이 옵션을 켜면 패널이 각 출처가 어느 국가와 네트워크에 속하는지, 어디에 신고해야 하는지도 알아냅니다. 조회에는 지역 인터넷 레지스트리의 공개 RDAP 서비스를 사용합니다. 패널은 IANA(data.iana.org)와 APNIC, ARIN, RIPE NCC, LACNIC, AFRINIC 같은 레지스트리에 접속해 공격자의 IP 주소를 보내며, 상대방은 이 서버의 주소도 보게 됩니다. 다른 제3자나 Mintyx 프로젝트의 서버는 거치지 않습니다.';

  @override
  String get panelAttackCopyIp => 'IP 복사';

  @override
  String get panelAttackReportNoMailApp =>
      '신고 메일을 열 수 있는 메일 앱이 없습니다. \'모두 복사\'를 눌러 메일에 붙여 넣으세요.';

  @override
  String get panelAppCategoryWeb => '웹사이트';

  @override
  String get panelAppCategoryContainer => '앱 실행';

  @override
  String get panelAppCategoryTools => '도구';

  @override
  String get panelAppCategoryAi => 'AI 도우미';

  @override
  String get panelAppDescNginx =>
      '웹사이트를 인터넷에 공개하고, 도메인을 이 서버의 다른 서비스로 연결할 수도 있습니다.';

  @override
  String get panelAppDescCaddy =>
      '웹사이트를 인터넷에 공개합니다. HTTPS 인증서는 자동으로 발급되고 갱신됩니다.';

  @override
  String get panelAppDescDocker =>
      '앱마다 따로 상자에 담아 실행합니다. 서로 영향을 주지 않고, 필요 없으면 통째로 지우면 됩니다.';

  @override
  String get panelAppDescVnstat => '이 서버가 시간별, 일별, 월별로 쓴 트래픽을 기록합니다.';

  @override
  String get panelAppDescIperf3 => '이 서버와 다른 컴퓨터 사이의 속도를 잽니다.';

  @override
  String get panelAppDescHtop =>
      '어떤 프로그램이 프로세서와 메모리를 쓰는지 보여 주고, 멈춘 프로그램을 끝낼 수 있습니다.';

  @override
  String get panelAppDescFail2ban =>
      '로그인 비밀번호를 계속 추측하는 상대를 한동안 차단합니다. 본인이 틀린 횟수도 셉니다.';

  @override
  String get panelAppDescClaudeCode =>
      'Anthropic이 만든 AI 코딩 도우미입니다. 원하는 일을 말하면 코드를 쓰고 파일을 고치고 명령을 실행합니다.';

  @override
  String get panelAppDescCodex =>
      'OpenAI가 만든 AI 코딩 도우미입니다. ChatGPT 계정으로 로그인하면 코드를 쓰고 파일을 고쳐 줍니다.';

  @override
  String get panelAppDescHermesAgent =>
      '오픈 소스 AI 도우미입니다. Telegram 같은 채팅 앱에서 말을 걸어 이 서버에서 일을 시킬 수 있습니다.';

  @override
  String get panelAppStatusNotInstalled => '설치 안 됨';

  @override
  String get panelAppStatusInstalled => '설치됨';

  @override
  String get panelAppStatusStopped => '중지됨';

  @override
  String get panelAppStatusFailed => '시작 실패';

  @override
  String get panelAppVersion => '버전';

  @override
  String get panelAppInstall => '설치';

  @override
  String get panelAppUninstall => '제거';

  @override
  String get panelAppStart => '시작';

  @override
  String get panelAppStop => '중지';

  @override
  String get panelAppBusyInstall => '설치 중…';

  @override
  String get panelAppBusyRemove => '제거 중…';

  @override
  String get panelAppBusyStart => '시작 중…';

  @override
  String get panelAppBusyStop => '중지 중…';

  @override
  String get panelAppBusyRestart => '다시 시작 중…';

  @override
  String panelAppDoneInstall(String name) {
    return '$name 설치 완료';
  }

  @override
  String panelAppDoneRemove(String name) {
    return '$name 제거 완료';
  }

  @override
  String panelAppDoneStart(String name) {
    return '$name 시작 완료';
  }

  @override
  String panelAppDoneStop(String name) {
    return '$name 중지 완료';
  }

  @override
  String panelAppDoneRestart(String name) {
    return '$name 다시 시작 완료';
  }

  @override
  String panelAppFailedInstall(String name) {
    return '$name 설치 실패';
  }

  @override
  String panelAppFailedRemove(String name) {
    return '$name 제거 실패';
  }

  @override
  String panelAppFailedStart(String name) {
    return '$name 시작 실패';
  }

  @override
  String panelAppFailedStop(String name) {
    return '$name 중지 실패';
  }

  @override
  String panelAppFailedRestart(String name) {
    return '$name 다시 시작 실패';
  }

  @override
  String panelAppStopConfirm(String name) {
    return '$name을(를) 중지할까요? 다시 시작하기 전까지는 서버가 부팅될 때도 자동으로 시작되지 않습니다.';
  }

  @override
  String panelAppRemoveConfirm(String name) {
    return '$name을(를) 제거할까요? 프로그램은 서버에서 삭제되지만 설정 파일은 남습니다.';
  }

  @override
  String get panelAppUnsupported => '이 서버에서는 앱을 관리할 수 없습니다';

  @override
  String get panelAppUnsupportedOs => '패널이 Linux에서 실행되고 있지 않습니다.';

  @override
  String get panelAppUnsupportedRoot =>
      '패널이 root 권한으로 실행되고 있지 않아 소프트웨어를 설치할 수 없습니다.';

  @override
  String get panelAppUnsupportedSystemd => '이 서버는 systemd를 사용하지 않습니다.';

  @override
  String get panelAppUnsupportedApt =>
      '현재는 apt를 쓰는 시스템(Debian, Ubuntu)만 지원합니다.';

  @override
  String panelAppPortTaken(int port) {
    return '$port번 포트는 이미 사용 중입니다. 라인이나 다른 소프트웨어가 쓰고 있을 수 있으니 먼저 비운 뒤 설치하세요.';
  }

  @override
  String get panelAppJobBusy => '이전 작업이 아직 진행 중입니다. 끝난 뒤 다시 시도하세요.';

  @override
  String get panelAppStateChanged => '앱 상태가 바뀌었습니다. 최신 상태를 확인한 뒤 다시 시도하세요.';

  @override
  String get panelAppSource =>
      '소프트웨어는 시스템 기본 패키지 저장소(apt)에서 서버가 직접 내려받으며, 제3자를 거치지 않습니다.';

  @override
  String get panelAppLog => '명령 출력';

  @override
  String get panelAppLastAction => '마지막 작업';

  @override
  String get panelAuditEmpty => '아직 기록이 없습니다';

  @override
  String get panelAuditLoadMore => '이전 기록 불러오기';

  @override
  String get panelAuditNoMore => '이전 기록이 없습니다';

  @override
  String panelAuditByToken(String name) {
    return '토큰: $name';
  }

  @override
  String panelAuditByKey(String name) {
    return '로그인 키: $name';
  }

  @override
  String panelAuditRepeated(int count, String time) {
    return '$count회, 마지막 $time';
  }

  @override
  String get panelAuditByCli => '서버 명령줄';

  @override
  String get panelAuditByServer => '서버에서';

  @override
  String get panelAuditActionSetup => '관리자 계정 생성';

  @override
  String get panelAuditActionLoginOk => '로그인';

  @override
  String get panelAuditActionLoginFail => '로그인 실패';

  @override
  String get panelAuditActionLogout => '로그아웃';

  @override
  String get panelAuditActionPasswordChange => '비밀번호 변경';

  @override
  String get panelAuditActionPasswordReset => '서버에서 비밀번호 재설정';

  @override
  String get panelAuditActionTotpEnable => '2단계 인증 켜기';

  @override
  String get panelAuditActionTotpDisable => '2단계 인증 끄기';

  @override
  String get panelAuditActionTokenCreate => 'API 토큰 생성';

  @override
  String get panelAuditActionTokenRevoke => 'API 토큰 폐기';

  @override
  String get panelAuditActionTokenRefused => '토큰 호출 거부';

  @override
  String get panelAuditActionApiCall => '토큰으로 API 호출';

  @override
  String get panelAuditActionFirewallOpen => '방화벽에서 포트 열기';

  @override
  String get panelAuditActionFirewallOpenFail => '방화벽에서 포트 열기 실패';

  @override
  String get panelAuditActionFirewallClose => '방화벽에서 포트 닫기';

  @override
  String get panelAuditActionFirewallCloseFail => '방화벽에서 포트 닫기 실패';

  @override
  String get panelAuditActionLineCreate => '라인 생성';

  @override
  String get panelAuditActionLineUpdate => '라인 변경';

  @override
  String get panelAuditActionLineDelete => '라인 삭제';

  @override
  String get panelAuditActionLineEnable => '라인 켜기';

  @override
  String get panelAuditActionLineDisable => '라인 끄기';

  @override
  String get panelAuditActionPortFree => '포트를 쓰던 프로그램 중지';

  @override
  String get panelAuditActionLineCoverSwitch => '위장 사이트 자동 교체';

  @override
  String get panelAuditActionClientCreate => '방문자 생성';

  @override
  String get panelAuditActionClientUpdate => '방문자 변경';

  @override
  String get panelAuditActionClientDelete => '방문자 삭제';

  @override
  String get panelAuditActionClientDisable => '방문자 일시 중지';

  @override
  String get panelAuditActionClientEnable => '방문자 재개';

  @override
  String get panelAuditActionClientResetTraffic => '방문자 트래픽 초기화';

  @override
  String get panelAuditActionClientRotate => '방문자 키 교체';

  @override
  String get panelAuditActionClientCycleReset => '방문자 트래픽 월간 초기화';

  @override
  String get panelAuditActionClientRemoteLineCreate => '다른 서버의 라인 병합';

  @override
  String get panelAuditActionClientRemoteLineUpdate => '병합한 라인 변경';

  @override
  String get panelAuditActionClientRemoteLineDelete => '병합한 라인 제거';

  @override
  String get panelAuditActionExitCreate => '출구 추가';

  @override
  String get panelAuditActionExitUpdate => '출구 변경';

  @override
  String get panelAuditActionExitDelete => '출구 삭제';

  @override
  String get panelAuditActionRoutingUpdate => '경로 변경';

  @override
  String get panelAuditActionRuleCreate => '분류 규칙 추가';

  @override
  String get panelAuditActionRuleUpdate => '분류 규칙 변경';

  @override
  String get panelAuditActionRuleDelete => '분류 규칙 삭제';

  @override
  String get panelAuditActionRuleReorder => '분류 규칙 순서 변경';

  @override
  String get panelAuditActionRuleFallback => '기본 출구 변경';

  @override
  String get panelAuditActionEngineRestart => '엔진 다시 시작';

  @override
  String get panelAuditActionSettingsUpdate => '설정 변경';

  @override
  String get panelAuditActionSettingsTraffic => '트래픽 규칙 변경';

  @override
  String get panelAuditActionSettingsConnection => '연결 시간 제한 변경';

  @override
  String get panelAuditActionReachConfigure => '연결성 검사 설정 변경';

  @override
  String get panelAuditActionReachCheck => '연결성 수동 검사';

  @override
  String get panelAuditActionReachTestEmail => '테스트 이메일 전송';

  @override
  String get panelAuditActionAttackConfigure => '공격 출처 조회 설정 변경';

  @override
  String get panelAuditActionAttackClear => '공격 기록 삭제';

  @override
  String get panelAuditActionAppInstall => '앱 설치';

  @override
  String get panelAuditActionAppInstallFail => '앱 설치 실패';

  @override
  String get panelAuditActionAppRemove => '앱 제거';

  @override
  String get panelAuditActionAppRemoveFail => '앱 제거 실패';

  @override
  String get panelAuditActionAppStart => '앱 시작';

  @override
  String get panelAuditActionAppStartFail => '앱 시작 실패';

  @override
  String get panelAuditActionAppStop => '앱 중지';

  @override
  String get panelAuditActionAppStopFail => '앱 중지 실패';

  @override
  String get panelAuditActionAppRestart => '앱 다시 시작';

  @override
  String get panelAuditActionAppRestartFail => '앱 다시 시작 실패';

  @override
  String get panelAuditActionLoginKeyAdd => '로그인 키 추가';

  @override
  String get panelAuditActionLoginKeyExchange => '토큰을 로그인 키로 교환';

  @override
  String get panelAuditActionLoginKeyUpdate => '로그인 키 변경';

  @override
  String get panelAuditActionLoginKeyRevoke => '로그인 키 삭제';

  @override
  String get panelAuditActionCertIssue => '인증서 발급';

  @override
  String get panelAuditActionCertIssueFail => '인증서 발급 실패';

  @override
  String get panelAuditActionCertRenew => '인증서 갱신';

  @override
  String get panelAuditActionCertRenewFail => '인증서 갱신 실패';

  @override
  String get panelAuditActionTerminalOpen => '터미널 열기';

  @override
  String get panelSettingsGeneral => '연결 및 구독';

  @override
  String get panelSettingsPublicHost => '공개 주소';

  @override
  String get panelSettingsPublicHostTip =>
      '클라이언트가 이 서버에 접속할 때 쓰는 도메인 또는 IP입니다. 공유 링크에 들어갑니다.';

  @override
  String get panelSettingsSubscriptionBaseUrl => '구독 URL 접두사';

  @override
  String get panelSettingsSubscriptionBaseUrlTip =>
      '구독 URL의 앞부분입니다(예: https://example.com:8443). 비워 두면 패널에 접속한 주소로 추정합니다.';

  @override
  String get panelSettingsRegion => '서버 위치';

  @override
  String get panelSettingsRegionTip => '새 REALITY 라인의 위장 사이트를 고를 때 사용됩니다.';

  @override
  String get panelSettingsTimeZone => '시간대';

  @override
  String get panelSettingsTimeZoneTip =>
      '방문자 트래픽의 월별 초기화는 이 시간대의 자정에 이루어집니다. 바꾸면 각 방문자의 다음 초기화가 새 시간대의 자정으로 옮겨지며, 사용량은 초기화되지 않습니다.';

  @override
  String get panelSettingsPublicHostInvalid => '도메인 또는 IP 주소를 스킴이나 포트 없이 입력하세요';

  @override
  String get panelSettingsSubscriptionBaseUrlInvalid =>
      '호스트가 있고 쿼리가 없는 http:// 또는 https:// 주소를 입력하세요(예: https://example.com:8443)';

  @override
  String get panelSettingsTimeZoneInvalid =>
      '서버가 인식하는 시간대를 선택하세요(예: Asia/Seoul)';

  @override
  String get panelSettingsNotSet => '설정 안 됨';

  @override
  String get panelSettingsTraffic => '트래픽 규칙';

  @override
  String get panelSettingsTrafficTip =>
      '모든 라인에 적용됩니다. 저장하면 Xray가 새 규칙으로 다시 시작되어 열려 있는 연결이 잠시 끊깁니다.';

  @override
  String get panelSettingsBlockChina => '중국 본토로 가는 트래픽 차단';

  @override
  String get panelSettingsBlockChinaTip =>
      'geosite:cn과 geoip:cn으로 판별하므로 어떤 사이트가 차단되는지는 Xray가 읽는 geo 파일에 따라 달라집니다.';

  @override
  String get panelSettingsBlockBitTorrent => 'BitTorrent 차단';

  @override
  String get panelSettingsBlockBitTorrentTip =>
      'BitTorrent는 서버가 저작권 신고를 받는 가장 흔한 원인입니다.';

  @override
  String get panelSettingsBlockIpv6 => 'IPv6 목적지 차단';

  @override
  String get panelSettingsBlockIpv6Tip => 'IPv6 주소로 가는 트래픽은 모두 막습니다.';

  @override
  String get panelSettingsIpv4Only => '외부 연결은 IPv4만 사용';

  @override
  String get panelSettingsIpv4OnlyTip =>
      '이 서버와 이 서버가 연결하는 출구 모두 IPv4로만 접속하고, 도메인도 IPv4 주소로만 해석합니다. IPv6 주소만 있는 사이트는 열리지 않습니다.';

  @override
  String get panelSettingsDnsServers => 'DNS 서버';

  @override
  String get panelSettingsDnsServersTip =>
      'IPv4만 사용할 때 Xray가 이 서버들로 이름을 해석합니다. 한 줄에 하나씩 https+local://1.1.1.1/dns-query, tcp://8.8.8.8:53 또는 IP 주소처럼 입력하세요(최대 8개).';

  @override
  String get panelSettingsDnsDefault => '기본값 사용';

  @override
  String panelSettingsDnsInvalid(String server) {
    return '올바른 DNS 서버 주소가 아닙니다: $server';
  }

  @override
  String panelSettingsDnsDuplicate(String server) {
    return '중복되었습니다: $server';
  }

  @override
  String get panelSettingsDnsTooMany => 'DNS 서버는 최대 8개까지 입력할 수 있습니다';

  @override
  String get panelSettingsDnsRequired => 'IPv4만 사용할 때는 DNS 서버를 하나 이상 입력하세요';

  @override
  String panelSettingsDnsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count개',
    );
    return '$_temp0';
  }

  @override
  String get panelSettingsConnection => '연결 시간 제한';

  @override
  String get panelSettingsConnectionTip =>
      '모든 라인에 적용됩니다. 저장하면 Xray가 다시 시작되어 열려 있는 연결이 잠시 끊깁니다.';

  @override
  String get panelSettingsConnIdle => '유휴 시간 제한';

  @override
  String panelSettingsConnIdleTip(int n) {
    return '데이터가 오가지 않는 연결을 몇 초 뒤에 끊을지 정합니다. 비워 두면 기본값 $n초를 씁니다. 오래 켜 두는 채팅이나 게임 연결이 자주 끊기면 늘리고, 서버의 연결을 빨리 정리하려면 줄이세요. 10~86400.';
  }

  @override
  String get panelSettingsHandshake => '핸드셰이크 제한 시간';

  @override
  String panelSettingsHandshakeTip(int n) {
    return '새 연결이 몇 초 안에 핸드셰이크를 마치지 못하면 끊을지 정합니다. 비워 두면 Xray 기본값 $n초를 씁니다. 네트워크가 아주 나쁜 클라이언트가 접속하지 못하면 늘리세요. 1~60.';
  }

  @override
  String get panelSettingsConnIdleRange => '10~86400 사이의 숫자를 입력하거나 비워 두세요';

  @override
  String get panelSettingsHandshakeRange => '1~60 사이의 숫자를 입력하거나 비워 두세요';

  @override
  String panelSettingsDefaultValue(String value) {
    return '기본값($value)';
  }

  @override
  String get panelLogEmpty => '아직 로그가 없습니다';

  @override
  String get panelLogCopyAll => '모두 복사';

  @override
  String get panelAccountSignIn => '로그인';

  @override
  String get panelAccountSignInNote =>
      '패널 관리자 계정으로 로그인합니다. Myntra는 비밀번호를 저장하지 않습니다.';

  @override
  String get panelAccountCode => '인증 코드';

  @override
  String get panelAccountCodeNote => '인증 앱에 표시된 6자리 코드를 입력하세요.';

  @override
  String get panelAccountCodeSixDigits => '코드는 6자리 숫자입니다';

  @override
  String get panelAccountPasswordAgain => '비밀번호 다시 입력';

  @override
  String get panelAccountWrongLogin => '사용자 이름 또는 비밀번호가 올바르지 않습니다';

  @override
  String get panelAccountWrongCode => '코드가 올바르지 않습니다. 휴대폰 시간이 정확한지 확인하세요.';

  @override
  String get panelAccountSignInExpired => '로그인 시간이 초과되었습니다. 비밀번호를 다시 입력하세요.';

  @override
  String get panelAccountLocked => '실패 횟수가 너무 많습니다. 15분 후에 다시 시도하세요.';

  @override
  String get panelAccountSessionEnded => '패널이 세션을 종료했습니다. 다시 로그인하세요.';

  @override
  String get panelAccountSignedIn => '패널에 로그인됨';

  @override
  String get panelAccountSessionNote => '이 페이지를 나가면 Myntra가 로그아웃합니다.';

  @override
  String get panelAccountSignOut => '로그아웃';

  @override
  String get panelAccountChangePassword => '비밀번호 변경';

  @override
  String get panelAccountPasswordNote => '변경하면 다른 모든 브라우저와 기기에서 로그아웃됩니다.';

  @override
  String get panelAccountCurrentPassword => '현재 비밀번호';

  @override
  String get panelAccountNewPassword => '새 비밀번호';

  @override
  String get panelAccountRepeatPassword => '새 비밀번호 확인';

  @override
  String get panelAccountPasswordRule => '10자 이상';

  @override
  String get panelAccountPasswordShort => '새 비밀번호는 10자 이상이어야 합니다';

  @override
  String get panelAccountPasswordTooLong => '새 비밀번호가 너무 깁니다(최대 72바이트)';

  @override
  String get panelAccountPasswordMismatch => '비밀번호가 일치하지 않습니다';

  @override
  String get panelAccountWrongPassword => '비밀번호가 올바르지 않습니다';

  @override
  String get panelAccountConfirmPassword => '패널 비밀번호로 확인';

  @override
  String get panelAccountTokenPasswordNote =>
      '토큰은 폐기할 때까지 유효하므로 만들 때 패널 비밀번호가 필요합니다.';

  @override
  String get panelAccountPasswordChanged => '비밀번호를 변경했습니다';

  @override
  String get panelAccountTotp => '2단계 인증';

  @override
  String get panelAccountTotpTurnOn => '2단계 인증 켜기';

  @override
  String get panelAccountTotpTurnOff => '2단계 인증 끄기';

  @override
  String get panelAccountTotpOffNote =>
      '2단계 인증을 켜면 로그인할 때 휴대폰 인증 앱의 코드도 입력해야 합니다.';

  @override
  String get panelAccountTotpOnNote =>
      '휴대폰을 잃어버렸다면 서버에서 mintyx reset-password -disable-totp를 실행해 끌 수 있습니다.';

  @override
  String get panelAccountTotpScan =>
      'Google Authenticator나 1Password 같은 인증 앱으로 코드를 스캔하세요.';

  @override
  String get panelAccountTotpKey => '키';

  @override
  String get panelAccountTotpKeyNote => '또는 앱에 키를 직접 입력하세요.';

  @override
  String get panelAccountTotpConfirmNote =>
      '확인을 위해 비밀번호와 앱에 표시된 코드를 입력하세요. 다른 브라우저와 기기에서는 로그아웃됩니다.';

  @override
  String get panelAccountTotpEnabled => '2단계 인증이 켜졌습니다';

  @override
  String get panelAccountTotpDisabled => '2단계 인증이 꺼졌습니다';

  @override
  String get panelAccountTotpSetupExpired => '키가 만료되었습니다. 다시 시작하세요.';

  @override
  String get panelAccountTotpDisableNote => '끄려면 비밀번호와 현재 코드를 입력하세요.';

  @override
  String get panelAccountTokens => 'API 토큰';

  @override
  String get panelAccountTokensNote =>
      'Myntra와 스크립트는 이 토큰으로 패널에 연결합니다. 토큰을 길게 누르거나 오른쪽 클릭하면 폐기할 수 있습니다.';

  @override
  String get panelSignInMode => '로그인 방식';

  @override
  String get panelSignInPassword => '비밀번호';

  @override
  String get panelSignInPasswordNote => '1단계 · 페어링 토큰, 계정은 패널 비밀번호';

  @override
  String get panelSignInKey => '키 쌍';

  @override
  String get panelSignInKeyNote => '2단계 · 개인 키는 이 Mac 키체인에 보관';

  @override
  String get panelSignInHardware => '변경 시 Touch ID';

  @override
  String get panelSignInHardwareNote => '3단계 · 변경에는 Touch ID나 이 Mac 로그인 암호 필요';

  @override
  String get panelSignInPasswordFooter =>
      '1단계: Myntra는 페어링할 때 받은 토큰으로 이 서버를 관리하며, 계정 및 보안을 열 때 패널 비밀번호를 묻습니다.';

  @override
  String get panelSignInKeyFooter =>
      '2단계: Myntra는 이 Mac 키체인에 있는 개인 키로 로그인하고, 패널에는 공개 키만 저장됩니다. 보기와 변경 모두 입력이 필요 없으며, 페어링 토큰은 더 이상 쓸 수 없습니다.';

  @override
  String get panelSignInHardwareFooter =>
      '3단계: 보기는 여전히 키 쌍으로 자동 로그인합니다. 라인, 방문자, 계정을 바꾸려면 Touch ID나 이 Mac 로그인 암호가 필요하며 한 번 확인하면 5분간 유효합니다. 변경용 키는 이 Mac의 Secure Enclave에 있어 밖으로 복사할 수 없습니다.';

  @override
  String get panelSignInNoHardware =>
      '이 Mac에는 Secure Enclave가 없어 변경 시 Touch ID를 쓸 수 없습니다.';

  @override
  String get panelSignInChanged => '로그인 방식을 바꿨습니다';

  @override
  String get panelSignInOldKeysLeft =>
      '로그인 방식을 바꿨지만 이 기기의 이전 키가 아직 패널에 남아 있습니다. 계정 및 보안에서 제거하세요.';

  @override
  String get panelSignInNotPairingToken =>
      '이 토큰은 페어링용이 아니어서 키로 교환할 수 없습니다. 배포 프로그램으로 서버를 다시 페어링하거나, 계정 및 보안에 비밀번호로 로그인한 뒤 그곳에서 만든 연결 코드로 다시 페어링하세요.';

  @override
  String panelSignInTouchIdReason(Object name) {
    return '$name 설정 변경';
  }

  @override
  String get panelSignInReadOnly =>
      '이 로그인은 보기만 할 수 있습니다. 변경하려면 Touch ID나 이 Mac 로그인 암호가 필요합니다';

  @override
  String get panelKeyRejected =>
      '패널이 이 기기의 로그인 키를 더 이상 받지 않습니다. 다른 곳에서 제거되었을 수 있습니다. 계정 및 보안에 비밀번호로 로그인하면 비밀번호 로그인으로 돌아가며, 서버를 다시 페어링할 수도 있습니다.';

  @override
  String get panelKeyCannotSign =>
      '이 Mac은 더 이상 로그인 키로 서명할 수 없습니다. 새 Mac으로 옮기거나 다른 Mac의 백업을 복원한 뒤에 이렇게 됩니다. 계정 및 보안에 비밀번호로 로그인하면 비밀번호 로그인으로 돌아가며, 서버를 다시 페어링할 수도 있습니다.';

  @override
  String get loginKeyCancelled => 'Touch ID를 취소했습니다';

  @override
  String get loginKeyDenied => 'Touch ID 또는 비밀번호가 일치하지 않습니다';

  @override
  String loginKeyFailed(Object message) {
    return '로그인 키 오류: $message';
  }

  @override
  String get panelAccountKeySignIn => '키 쌍으로 로그인';

  @override
  String get panelAccountTouchIdSignIn => 'Touch ID로 로그인';

  @override
  String get panelAccountKeySignInNote =>
      '이 서버는 이 Mac의 키 쌍으로 로그인하므로 비밀번호가 필요 없습니다.';

  @override
  String get panelAccountTouchIdSignInNote =>
      '계정 및 보안에는 Touch ID나 이 Mac 로그인 암호가 필요하며 한 번 확인하면 5분간 유효합니다.';

  @override
  String get panelAccountKeySessionNote => '이 Mac의 키 쌍으로 로그인했습니다.';

  @override
  String get panelAccountLoginKeys => '로그인 키';

  @override
  String get panelAccountNoLoginKeys => '로그인 키가 없습니다';

  @override
  String get panelAccountLoginKeysNote =>
      '이 기기들은 비밀번호 없이 로그인합니다. 기기를 잃어버렸다면 해당 키를 길게 누르거나 오른쪽 클릭해 제거하세요.';

  @override
  String get panelAccountThisDevice => '이 기기';

  @override
  String get panelLoginKeyHardware => '하드웨어';

  @override
  String get panelLoginKeySoftware => '소프트웨어';

  @override
  String get panelAccountRemoveLoginKey => '키 제거';

  @override
  String panelAccountRemoveLoginKeyTip(Object name) {
    return '“$name”을(를) 제거할까요? 이 키를 가진 기기는 더 이상 이 키로 로그인할 수 없습니다.';
  }

  @override
  String panelAccountLoginKeyRemoved(Object name) {
    return '“$name”을(를) 제거했습니다';
  }

  @override
  String get panelAccountNoTokens => '아직 토큰이 없습니다';

  @override
  String get panelAccountNewToken => '새 토큰';

  @override
  String get panelAccountTokenScope => '권한';

  @override
  String get panelAccountTokenRead => '읽기 전용';

  @override
  String get panelAccountTokenWrite => '읽기 및 쓰기';

  @override
  String get panelAccountTokenScopeNote =>
      '읽기 전용 토큰은 볼 수만 있고 아무것도 변경할 수 없습니다. 어떤 토큰도 계정을 관리할 수 없습니다.';

  @override
  String get panelAccountTokenNameNote =>
      '기기나 스크립트처럼 토큰을 어디에 쓰는지 알 수 있는 이름을 정하세요.';

  @override
  String get panelAccountTokenLimit =>
      '패널에는 토큰을 최대 50개까지 둘 수 있습니다. 먼저 하나를 폐기하세요.';

  @override
  String get panelAccountTokenCreated => '토큰을 만들었습니다';

  @override
  String get panelAccountTokenOnce =>
      '지금 토큰을 복사하세요. 패널은 해시만 저장하므로 다시 표시할 수 없습니다.';

  @override
  String panelAccountTokenUsed(String created, String used) {
    return '$created에 생성, 마지막 사용 $used';
  }

  @override
  String panelAccountTokenUnused(String created) {
    return '$created에 생성, 사용한 적 없음';
  }

  @override
  String get panelAccountRevoke => '폐기';

  @override
  String panelAccountRevokeTip(String name) {
    return '“$name”을(를) 폐기할까요? 이 토큰을 쓰는 곳은 더 이상 패널에 연결할 수 없습니다. 이 Myntra가 이 토큰으로 연결되어 있다면 다시 페어링할 때까지 이 서버를 관리할 수 없습니다.';
  }

  @override
  String panelAccountTokenRevoked(String name) {
    return '“$name”을(를) 폐기했습니다';
  }

  @override
  String get panelAccountConnect => '다른 기기 연결';

  @override
  String get panelAccountCreateCode => '연결 코드 만들기';

  @override
  String get panelAccountConnectNote =>
      '읽기 및 쓰기 권한의 새 토큰을 만듭니다. 다른 기기에서 코드를 스캔하거나 “Mintyx 패널 추가”에 붙여 넣으세요.';

  @override
  String get panelAccountSshOnly =>
      '이 패널은 SSH로만 연결할 수 있어 연결 코드로 공유할 수 없습니다. 다른 기기는 mintyx-deploy로 페어링하세요.';

  @override
  String get panelAccountConnectionCode => '연결 코드';

  @override
  String get panelAccountCopyCode => '코드 복사';

  @override
  String panelAccountConnectOnce(String name) {
    return '이 코드에는 새 토큰 “$name”이(가) 들어 있으며 지금 한 번만 표시됩니다. 기기 연결을 끊으려면 API 토큰에서 이 토큰을 폐기하세요.';
  }

  @override
  String get panelAccountConnectPinned =>
      '코드에는 패널 자체 인증서도 들어 있으며, 다른 기기는 이 인증서만 받아들입니다. 다른 인증서를 쓰는 HTTPS 리버스 프록시가 패널 앞에 있으면 그 기기는 연결을 거부합니다. 프록시가 X-Forwarded-Proto 헤더를 보내도록 설정한 뒤 코드를 다시 만드세요.';

  @override
  String panelAccountConnectLoopback(String host) {
    return '이 패널은 로컬 주소($host)로 페어링되어 있습니다(예: SSH 터널). 코드에도 이 주소가 들어가므로 이 컴퓨터에서 터널이 열려 있을 때만 연결할 수 있습니다.';
  }

  @override
  String get panelAccountPlainHttpWarning =>
      '암호화되지 않은 HTTP입니다. 비밀번호와 로그인 세션이 평문으로 전송됩니다. HTTPS나 SSH로 다시 페어링하세요.';

  @override
  String get panelVisitorSavedHere => '저장했고 이 기기의 프로필도 새 설정을 사용합니다';

  @override
  String get panelVisitorSavedStale =>
      '저장했지만 이 기기의 프로필은 아직 이전 설정을 사용합니다. 업데이트하세요';

  @override
  String panelVisitorDeleteProfilesTipMany(String names) {
    return '이 기기의 서버에서 $names도 삭제할까요? 이 방문자의 키를 사용했기 때문에 더 이상 연결할 수 없습니다.';
  }

  @override
  String panelQuotedName(String name) {
    return '“$name”';
  }

  @override
  String get panelClock => '시계';

  @override
  String get panelClockLocalTime => '이 기기 시간';

  @override
  String get panelClockServerTime => '서버 시간';

  @override
  String get panelClockBothTimes => '둘 다';

  @override
  String get panelClockSystemFormat => '시스템 형식';

  @override
  String get panelClock12Hour => '12시간제';

  @override
  String get panelClock24Hour => '24시간제';

  @override
  String get panelClockAm => '오전';

  @override
  String get panelClockPm => '오후';

  @override
  String get closeAllWindows => '모든 창 닫기';

  @override
  String get panelTerminal => '터미널';

  @override
  String get panelTerminalClosed => '터미널 연결이 닫혔습니다';

  @override
  String panelTerminalExited(int code) {
    return '프로세스가 코드 $code(으)로 종료되었습니다';
  }

  @override
  String get panelAppOpen => '열기';

  @override
  String get panelAppStatusOthers => '다른 계정에 설치됨';

  @override
  String get panelAppOthers => '다른 계정의 설치본';

  @override
  String get panelAppOthersTip =>
      '이 계정들이 각자의 홈 폴더에 설치한 것입니다. 패널은 목록에 표시만 하고 제거하지 않습니다. 필요하면 root용으로 따로 설치할 수 있습니다.';

  @override
  String get panelHermesModel => '기본 모델';

  @override
  String get panelHermesProvider => '제공자';

  @override
  String get panelHermesModelTip => '모델만 바뀌고 제공자는 그대로입니다.';

  @override
  String get panelHermesModelInvalid =>
      '모델 이름은 영문자, 숫자와 . _ : / @ + -만 쓸 수 있고, 영문자나 숫자로 시작하며 최대 128자입니다.';

  @override
  String get panelHermesSoul => '페르소나';

  @override
  String get panelHermesSoulHint => 'Hermes가 누구이고 어떻게 말하는지';

  @override
  String get panelHermesSoulTip => '저장하면 페르소나 전체가 바뀝니다.';

  @override
  String get panelHermesSoulTooLong => '페르소나는 48 KiB 이하의 텍스트여야 합니다.';

  @override
  String get panelHermesSoulRefused =>
      '페르소나 파일이 링크이거나 일반 파일이 아니거나 너무 커서 패널이 건드리지 않습니다. SSH로 변경하세요.';

  @override
  String get panelHermesApplyTip => '바꾼 내용은 새 대화부터 적용됩니다.';

  @override
  String get panelHermesPause => '긴급 정지';

  @override
  String get panelHermesResume => '재개';

  @override
  String get panelHermesPaused => '긴급 정지됨';

  @override
  String get panelHermesPauseTip => '예약 작업과 자동 답장을 멈춥니다. 진행 중인 대화는 끊기지 않습니다.';

  @override
  String get panelHermesPauseReason => '사유';

  @override
  String get panelHermesPauseReasonHint => '선택 사항';

  @override
  String get panelHermesPauseReasonInvalid => '사유는 한 줄, 최대 200자입니다.';

  @override
  String get panelHermesGateways => '채팅 앱 자동 답장';

  @override
  String get panelHermesGatewayMissing => '자동 답장 서비스를 찾지 못했습니다';

  @override
  String get panelHermesGatewayNone =>
      '터미널에서 채팅 앱을 고르세요. 백그라운드 실행 방법을 물으면 “System service”를 고르고 사용자에 root를 입력하세요.';

  @override
  String get panelHermesGatewayLog => '로그';

  @override
  String panelHermesCommandFailed(String message) {
    return 'Hermes 명령이 실패했습니다: $message';
  }

  @override
  String get panelReachHostAlerts => '호스트 리소스 알림';

  @override
  String get panelReachHostAlertsHelp =>
      '서버의 디스크나 메모리가 부족해지면 메일을 보내고, 회복되면 한 통 더 보냅니다. 5분마다 확인하며 두 번 연속 부족할 때만 보냅니다. 정기 검사와는 별개지만 아래 메일 서버 설정이 필요합니다.';

  @override
  String get panelSettingsMore => '추가 설정';

  @override
  String get panelSettingsMoreTip => '웹 패널 설정의 나머지는 이 페이지들에 있습니다.';

  @override
  String get panelAuditActionHermesPause => 'Hermes 긴급 정지';

  @override
  String get panelAuditActionHermesResume => 'Hermes 재개';

  @override
  String get panelAuditActionHermesModel => 'Hermes 모델 변경';

  @override
  String get panelAuditActionHermesSoul => 'Hermes 페르소나 변경';

  @override
  String get panelAuditActionHermesGatewayStart => 'Hermes 게이트웨이 시작';

  @override
  String get panelAuditActionHermesGatewayStartFail => 'Hermes 게이트웨이 시작 실패';

  @override
  String get panelAuditActionHermesGatewayStop => 'Hermes 게이트웨이 중지';

  @override
  String get panelAuditActionHermesGatewayStopFail => 'Hermes 게이트웨이 중지 실패';

  @override
  String get panelAuditActionHermesGatewayRestart => 'Hermes 게이트웨이 재시작';

  @override
  String get panelAuditActionHermesGatewayRestartFail => 'Hermes 게이트웨이 재시작 실패';

  @override
  String get mintyxDeployGuide => '단독 배포 가이드';

  @override
  String get mintyxDeployTitle => 'Mintyx 서버 배포';

  @override
  String get mintyxDeployAction => '배포';

  @override
  String get mintyxDeploySubtitle =>
      'SSH로 한 번 연결해 Mintyx 패널과 프록시 회선을 설치하고 이 기기와 페어링합니다.';

  @override
  String get mintyxServerHostHint => '서버 IP 또는 호스트 이름';

  @override
  String get mintyxSshPortHint => 'SSH 포트';

  @override
  String get mintyxSshUserHint => 'SSH 사용자 이름(root 또는 sudo)';

  @override
  String get mintyxAuthPrivateKey => 'SSH 키';

  @override
  String get mintyxSshPasswordHint => 'SSH / sudo 비밀번호';

  @override
  String get mintyxPrivateKeyHint => 'OpenSSH 또는 PEM 개인 키 붙여넣기';

  @override
  String get mintyxImportKeyFile => '키 파일 불러오기';

  @override
  String get mintyxKeyPassphraseHint => '키 암호 구문(암호화된 경우)';

  @override
  String get mintyxServerNameHint => '표시 이름(선택 사항)';

  @override
  String get mintyxDomainHint => '이 VPS를 가리키는 도메인(선택 사항)';

  @override
  String get mintyxDomainTip =>
      '이 서버를 가리키는 도메인을 입력하면 Let\'s Encrypt 인증서와 함께 NaiveProxy 및 Hysteria2 회선이 자동으로 설정됩니다.';

  @override
  String get mintyxAdvancedOptions => '고급 옵션';

  @override
  String get mintyxSkipFirstLine => '3x-ui 이전용 첫 회선 생성 건너뛰기';

  @override
  String get mintyxSkipFirstLineTip =>
      '관리자 계정만 만든 뒤 멈추어 3x-ui 데이터를 가져오기 전에 443 포트를 비워 둡니다.';

  @override
  String get mintyxInvalidHost => '올바른 서버 IP 주소 또는 호스트 이름을 입력하세요.';

  @override
  String get mintyxInvalidPort => '1에서 65535 사이의 SSH 포트를 입력하세요.';

  @override
  String get mintyxInvalidUser => '공백 없는 올바른 SSH 사용자 이름을 입력하세요.';

  @override
  String get mintyxPasswordRequired => 'SSH 비밀번호를 입력하세요.';

  @override
  String get mintyxPrivateKeyRequired => 'SSH 개인 키를 붙여넣거나 불러오세요.';

  @override
  String get mintyxExpectedHostKeyHint => '예상 SSH 호스트 키 또는 SHA256 지문(선택)';

  @override
  String get mintyxInvalidHostKeyFingerprint =>
      '올바른 SHA256:... 지문 또는 OpenSSH 호스트 공개 키를 입력하세요.';

  @override
  String get mintyxHostKeyTrustTitle => 'SSH 호스트 키 확인';

  @override
  String mintyxHostKeyTrustDesc(
    String endpoint,
    String keyType,
    String fingerprint,
  ) {
    return '$endpoint($keyType)에 처음 연결합니다. 자격 증명을 보내기 전에 이 SHA-256 지문을 VPS 콘솔과 대조하세요:\n\n$fingerprint\n\n이 호스트 키를 신뢰하고 계속할까요?';
  }

  @override
  String get mintyxHostKeyChangedTitle => 'SSH 호스트 키 변경됨';

  @override
  String mintyxHostKeyChangedDesc(
    String endpoint,
    String keyType,
    String previous,
    String presented,
  ) {
    return '$endpoint($keyType)의 SSH 호스트 키가 저장된 키와 일치하지 않습니다(예: VPS 재설치 후).\n\n저장됨: $previous\n새 키: $presented\n\n저장된 키를 교체하고 계속할까요?';
  }

  @override
  String get mintyxStepInspect => '서버 환경 확인';

  @override
  String get mintyxStepPanel => 'Mintyx 패널 설치';

  @override
  String get mintyxStepXray => '라우팅 엔진 설치';

  @override
  String get mintyxStepService => 'systemd 서비스 시작';

  @override
  String get mintyxStepSetup => '관리자 계정 설정';

  @override
  String get mintyxStepLine => '프록시 회선 생성';

  @override
  String get mintyxStepFirewall => '방화벽 포트 개방';

  @override
  String get mintyxStepMyntra => 'Myntra와 페어링';

  @override
  String get mintyxDeploySuccessTitle => '서버 배포 완료';

  @override
  String get mintyxAlreadyDeployedTitle => '기존 Mintyx 서버에 연결됨';

  @override
  String get mintyxAlreadyDeployedNote =>
      '이 서버에는 이미 Mintyx가 설정되어 있어 기존 관리자 정보와 회선을 그대로 유지했습니다.';

  @override
  String get mintyxAdminCredentials => '관리자 자격 증명';

  @override
  String get mintyxAdminPasswordOnceNote => '이 관리자 비밀번호는 한 번만 표시되므로 지금 저장하세요.';

  @override
  String get mintyxCopyPassword => '비밀번호 복사';

  @override
  String get mintyxPairedStatus => '이 기기와 페어링됨';

  @override
  String get mintyxLineSkippedNote => '이전 옵션에 따라 첫 회선 생성을 건너뛰었습니다.';

  @override
  String get mintyxOpenServer => '서버 열기';

  @override
  String get panelRepairServer => '서버 다시 페어링';

  @override
  String get mintyxRepairSubtitle =>
      'root 또는 sudo 계정으로 SSH에 한 번 로그인하여 이 기기의 제한된 터널 키와 패널 토큰을 교체합니다. 기존 계정과 회선은 유지됩니다.';

  @override
  String get mintyxRepairAction => '다시 페어링';

  @override
  String get mintyxRepairSuccess => '서버를 다시 페어링했습니다';

  @override
  String get panelSettingsMaintenance => '서버 유지 관리';

  @override
  String get panelSettingsMaintenanceTip =>
      '관리자 SSH 자격 증명을 저장하지 않고 root 또는 sudo SSH로 직접 실행합니다.';

  @override
  String get mintyxUpgradeTitle => '서버 구성 요소 업그레이드';

  @override
  String get mintyxUpgradeSubtitle =>
      'SSH를 통해 Mintyx 패널, Xray, Caddy Naive를 업데이트하고 서비스를 다시 시작합니다.';

  @override
  String get mintyxUpgradeUpdateGeo => 'GeoIP 및 GeoSite 데이터도 새로 고침';

  @override
  String get mintyxUpgradeAction => '업그레이드';

  @override
  String get mintyxUpgradeDoneTitle => '구성 요소 업데이트 완료';

  @override
  String get mintyxComponentCaddy => 'Caddy Naive';

  @override
  String get mintyxResetPasswordTitle => '관리자 비밀번호 재설정';

  @override
  String get mintyxResetPasswordSubtitle =>
      'SSH를 통해 패널 관리자 계정의 새 일회용 비밀번호를 생성합니다.';

  @override
  String get mintyxResetDisableTotp => '2단계 인증(2FA) 끄기';

  @override
  String get mintyxResetDisableTotpTip => '인증 앱을 사용할 수 없게 된 경우 이 옵션을 켜세요.';

  @override
  String get mintyxResetPasswordAction => '비밀번호 재설정';

  @override
  String get mintyxResetPasswordDoneTitle => '관리자 비밀번호 재설정됨';

  @override
  String get mintyxResetTotpDisabledDone => '2단계 인증이 해제되었습니다.';

  @override
  String mintyxErrorInvalidInput(String reason) {
    return '잘못된 배포 입력: $reason';
  }

  @override
  String get mintyxErrorUnreachable =>
      'SSH로 서버에 연결할 수 없습니다. IP 주소, 포트, 방화벽을 확인하세요.';

  @override
  String get mintyxErrorAuthFailed =>
      'SSH 인증에 실패했습니다. 사용자 이름과 비밀번호 또는 개인 키를 확인하세요.';

  @override
  String get mintyxErrorHostKeyChanged => '서버의 SSH 호스트 키가 변경되어 승인되지 않았습니다.';

  @override
  String get mintyxErrorHostKeyUntrusted => '서버의 SSH 호스트 키가 신뢰되지 않았습니다.';

  @override
  String get mintyxErrorHostKeyMismatch => '서버의 SSH 호스트 키가 예상 지문과 일치하지 않습니다.';

  @override
  String get mintyxErrorNeedsRoot => '이 SSH 사용자는 sudo로 root 권한을 얻을 수 없습니다.';

  @override
  String get mintyxErrorPassphraseRequired =>
      '이 SSH 개인 키는 암호화되어 있습니다. 암호 구문을 입력하세요.';

  @override
  String get mintyxErrorPassphraseWrong => 'SSH 개인 키의 암호 구문이 올바르지 않습니다.';

  @override
  String get mintyxErrorBadKey =>
      'SSH 개인 키를 읽을 수 없습니다. 유효한 OpenSSH 또는 PEM 키를 사용하세요.';

  @override
  String mintyxErrorUnsupportedServer(String reason) {
    return '지원되지 않는 서버($reason). Mintyx는 systemd 기반 Linux(x86_64 또는 arm64)가 필요합니다.';
  }

  @override
  String get mintyxErrorNoPayload =>
      '이 아키텍처용 Mintyx 서버 바이너리를 다운로드하거나 찾을 수 없습니다.';

  @override
  String get mintyxErrorUploadCorrupt =>
      '업로드된 바이너리의 SHA-256 검증에 실패했습니다. 다시 시도하세요.';

  @override
  String get mintyxErrorNoCoverSite =>
      '패널이 REALITY에 사용할 연결 가능한 TLS 커버 사이트를 찾지 못했습니다.';

  @override
  String get mintyxErrorPanelNotAnswering =>
      'Mintyx 서비스가 시작되었지만 API가 시간 내에 응답하지 않았습니다.';

  @override
  String get mintyxErrorPanelTaken =>
      '설치 중 다른 root 세션이 패널을 먼저 초기화했습니다. 서버 접근을 확인하세요.';

  @override
  String mintyxErrorPanel(String reason) {
    return '패널 오류: $reason';
  }

  @override
  String get mintyxErrorNotDeployed => '이 서버에는 아직 Mintyx가 설치되어 있지 않습니다.';

  @override
  String get mintyxErrorPanelTooOld =>
      '서버의 Mintyx 버전이 오래되어 이 작업을 지원하지 않습니다. 먼저 서버 구성 요소를 업그레이드하세요.';

  @override
  String get mintyxErrorTooManyTokens =>
      '패널의 API 토큰 한도에 도달했습니다. 사용하지 않는 토큰을 먼저 폐기하세요.';

  @override
  String get mintyxErrorPanelServesTls =>
      '패널이 SSH 터널링에 필요한 로컬 평문 HTTP 대신 TLS로 대기 중입니다.';

  @override
  String get mintyxErrorSshdForwardingDisabled =>
      '서버의 sshd가 로컬 TCP 포워딩을 거부했습니다. sshd_config에서 AllowTcpForwarding을 활성화하세요.';

  @override
  String get mintyxErrorLinkVerifyFailed =>
      '서버에서 제한된 mintyx-link SSH 터널을 확인할 수 없습니다.';

  @override
  String get mintyxErrorPairingFailed =>
      '서버 설정은 완료되었지만 이 기기에 페어링 정보를 저장하지 못했습니다.';

  @override
  String get mintyxErrorTimeout => '서버 응답 대기 시간이 초과되었습니다.';

  @override
  String get mintyxErrorCanceled => '작업이 취소되었습니다.';

  @override
  String get mintyxErrorUnknown => '배포에 실패했습니다.';

  @override
  String get fingerprint => '내 지문';

  @override
  String fingerprintRisk(Object count) {
    return '$count개 항목이 나를 드러냅니다';
  }

  @override
  String fingerprintNotice(Object count) {
    return '주의 $count개';
  }

  @override
  String get fingerprintGood => '모두 일치';

  @override
  String get fingerprintOffline => '연결하거나 캐릭터를 선택하세요';

  @override
  String get fingerprintMatch => '한 번에 맞추기';

  @override
  String fingerprintMatchMessage(Object changes) {
    return '컴퓨터 전체의 설정이 바뀝니다.\n\n$changes\n\n새 언어를 모든 앱에 적용하려면 로그아웃했다가 다시 로그인하세요.';
  }

  @override
  String get fingerprintGroupExit => '출구';

  @override
  String get fingerprintGroupExposure => '유출';

  @override
  String get fingerprintGroupSystem => '이 컴퓨터';

  @override
  String get fingerprintGroupBrowser => '브라우저';

  @override
  String get fingerprintRunCheck => '검사';

  @override
  String get fingerprintCheckAgain => '다시 검사';

  @override
  String get fingerprintChecking => '검사 중…';

  @override
  String get fingerprintExposureIntro =>
      '시스템 프록시를 쓰지 않는 앱에서 내 주소가 드러나는지 확인합니다. ipify.org와 ip-api.com에 접속하며 일부 요청은 프록시를 거치지 않습니다.';

  @override
  String get fingerprintBrowserIntro =>
      '기본 브라우저로 이 컴퓨터의 페이지를 열어 모든 사이트가 읽을 수 있는 정보를 확인합니다. 결과는 여기에만 남습니다. 드러나는 주소는 ipify.org, ip-api.com, Google과 Cloudflare의 통화 서버에 물어봅니다.';

  @override
  String get fingerprintBrowserReopen => '다시 열기';

  @override
  String get fingerprintBrowserNoAnswer => '브라우저가 결과를 보내지 않았습니다.';

  @override
  String get fingerprintAddress => '주소';

  @override
  String get fingerprintCountry => '국가 또는 지역';

  @override
  String get fingerprintOperator => '통신사';

  @override
  String get fingerprintIpType => '주소 유형';

  @override
  String get fingerprintReputation => '평판';

  @override
  String get fingerprintReputationClean => '평판 양호';

  @override
  String get fingerprintReputationProxy => '프록시 또는 VPN으로 등록됨';

  @override
  String get fingerprintReputationAbuse => '악용 기록 있음';

  @override
  String get fingerprintDirectV4 => '직접 연결 앱';

  @override
  String get fingerprintDirectV6 => 'IPv6';

  @override
  String get fingerprintResolver => 'DNS 서버';

  @override
  String get fingerprintTimeZone => '시간대';

  @override
  String get fingerprintRegion => '지역 형식';

  @override
  String get fingerprintDefaultBrowser => '기본 브라우저';

  @override
  String get fingerprintSystemVersion => '시스템';

  @override
  String get fingerprintWebRtc => 'WebRTC';

  @override
  String get fingerprintUserAgent => '브라우저';

  @override
  String get fingerprintAutomation => '자동화';

  @override
  String get fingerprintGpu => '그래픽';

  @override
  String get fingerprintScreen => '화면';

  @override
  String get fingerprintHardware => '코어와 메모리';

  @override
  String get fingerprintCanvas => '캔버스';

  @override
  String get fingerprintAudio => '오디오';

  @override
  String get fingerprintFonts => '글꼴';

  @override
  String get fingerprintUnknown => '알 수 없음';

  @override
  String get fingerprintNotExposed => '노출되지 않음';

  @override
  String get fingerprintNotFound => '감지되지 않음';

  @override
  String get fingerprintFound => '감지됨';

  @override
  String fingerprintTimeZoneTip(Object zone) {
    return '맞는 시간대는 $zone입니다.';
  }

  @override
  String fingerprintLanguageTip(Object language) {
    return '맞는 언어는 $language입니다.';
  }

  @override
  String get fingerprintRegionTip => '다른 국가로 설정되어 있습니다.';

  @override
  String get fingerprintHostingTip => '사이트는 이 주소가 데이터 센터의 것임을 알 수 있습니다.';

  @override
  String get fingerprintReputationTip => '일부 사이트는 이런 주소에 추가 확인을 요구합니다.';

  @override
  String get fingerprintDirectTip =>
      '시스템 프록시를 쓰지 않는 앱은 이 주소를 드러냅니다. 보호를 켜면 그런 앱도 출구를 거칩니다.';

  @override
  String get fingerprintResolverTip => '도메인이 출구와 다른 국가에서 조회됩니다.';

  @override
  String get fingerprintBrowserAddressTip => '브라우저가 다른 출구로 나갑니다.';

  @override
  String get fingerprintWebRtcTip => '프록시를 켜도 모든 사이트가 이 주소를 읽을 수 있습니다.';

  @override
  String get fingerprintUserAgentTip => '이 컴퓨터와 다른 시스템으로 표시됩니다.';

  @override
  String get fingerprintAutomationTip => '사이트에는 프로그램이 조작하는 브라우저로 보입니다.';

  @override
  String get fingerprintGpuTip => '가상 머신처럼 보입니다.';

  @override
  String get fingerprintSuggested => '맞음';

  @override
  String get fingerprintCurrent => '사용 중';

  @override
  String get fingerprintOthers => '기타';

  @override
  String get fingerprintTimeZoneAdminPrompt => '시간대를 변경하려면 관리자 암호가 필요합니다.';

  @override
  String get fingerprintTimeZoneAutomatic =>
      '변경했지만 시스템이 위치에 따라 시간대를 설정하므로 되돌아갈 수 있습니다.';

  @override
  String fingerprintLanguageMessage(Object language) {
    return '컴퓨터 전체의 언어와 지역 형식을 $language(으)로 바꿉니다. 모든 앱에 적용하려면 로그아웃했다가 다시 로그인하세요.';
  }

  @override
  String get fingerprintChanged => '변경했습니다';

  @override
  String get fingerprintUnchanged => '변경하지 않았습니다';

  @override
  String get fingerprintChangeFailed => '시스템이 변경을 받아들이지 않았습니다';

  @override
  String get fingerprintBrowserHandedOver => '방금 열린 Windows 설정에서 선택하세요';

  @override
  String get fingerprintPageTitle => 'Myntra 브라우저 검사';

  @override
  String get fingerprintPageRunning => '몇 초 정도 걸립니다…';

  @override
  String get fingerprintPageDone => '완료했습니다. 이 페이지를 닫고 Myntra로 돌아가세요.';

  @override
  String get fingerprintPageFailed => '결과가 Myntra에 전달되지 않았습니다. 다시 검사하세요.';

  @override
  String get fingerprintMatched => '맞춤 완료';

  @override
  String get fingerprintExitTip => '출구가 이 캐릭터의 지역에 없습니다. 노드를 바꾸세요.';

  @override
  String get fingerprintPickNode => '노드 변경';

  @override
  String get fingerprintPersonas => '캐릭터 선택';

  @override
  String get fingerprintPersonaFollow => '출구 따라가기';

  @override
  String get fingerprintPersonaUsEast => '동부 엉클 샘';

  @override
  String get fingerprintPersonaUsWest => '실리콘밸리 개발자';

  @override
  String get fingerprintPersonaUsDesigner => 'LA 디자이너';

  @override
  String get fingerprintPersonaTokyo => '도쿄 벚꽃 아가씨';

  @override
  String get fingerprintPersonaSeoul => '서울 여대생';

  @override
  String get fingerprintPersonaSingapore => '싱가포르 은행원';

  @override
  String get fingerprintPersonaBeijing => '베이징 토박이 마이크맨';

  @override
  String get fingerprintSalesCountry => '판매 지역';

  @override
  String get fingerprintChineseModel => '중국판';

  @override
  String get fingerprintChineseModelTip =>
      '중국 본토 판매용 제품입니다. 사이트에서는 읽을 수 없지만 이 컴퓨터에 설치된 프로그램은 읽을 수 있습니다.';

  @override
  String get fingerprintChineseBrowserTip => '중국산 브라우저입니다.';

  @override
  String get fingerprintChinaTip => '중국과 관련 있음이 드러납니다.';

  @override
  String get fingerprintOutdatedTip => '버전이 너무 오래되었습니다. 업데이트하세요.';

  @override
  String get fingerprintAlteredTip =>
      '일반 컴퓨터와 다릅니다. 확장 프로그램이나 개인정보 설정이 바꿨을 수 있습니다.';

  @override
  String get fingerprintBrowserLanguageTip =>
      '‘한 번에 맞추기’는 시스템만 바꿉니다. 브라우저에 반영되지 않으면 브라우저 설정에서 바꾸세요.';

  @override
  String get fingerprintChineseLanguageTip =>
      '언어 목록에 중국어가 있으며 ‘한 번에 맞추기’로도 지워지지 않습니다. 시스템 설정에서 삭제하세요.';

  @override
  String get fingerprintGroupPrivacy => '개인정보';

  @override
  String get fingerprintLocation => '위치';

  @override
  String get fingerprintLocationTip =>
      '허용한 사이트와 앱은 어떤 노드를 쓰든 실제 위치를 읽을 수 있습니다. 끄면 ‘나의 찾기’와 Wi-Fi 이름으로 제외하는 기능도 작동하지 않습니다.';

  @override
  String get fingerprintLocationApps => '허용된 앱';

  @override
  String get fingerprintLocationAppsNone => '허용된 앱이 없습니다.';

  @override
  String get fingerprintLocationAppsRefused =>
      '시스템이 목록을 보여 주지 않았습니다. 시스템 설정에서 확인하세요.';

  @override
  String get fingerprintLocationAdminPrompt =>
      '위치를 사용할 수 있는 앱을 확인하려면 관리자 암호가 필요합니다.';

  @override
  String get fingerprintOpenSettings => '시스템 설정';

  @override
  String get fingerprintComputerName => '컴퓨터 이름';

  @override
  String get fingerprintComputerNameTip =>
      '사용자의 이름이 들어 있습니다. 같은 네트워크의 기기와 이 컴퓨터에 설치된 모든 프로그램이 볼 수 있습니다.';

  @override
  String get fingerprintComputerNameInvalid => '짧은 영문자와 숫자로 된 이름을 사용하세요.';

  @override
  String get fingerprintComputerNameAdminPrompt =>
      '컴퓨터 이름을 변경하려면 관리자 암호가 필요합니다.';

  @override
  String get fingerprintRename => '이름 변경';

  @override
  String get fingerprintChangedAfterRestart => '변경했습니다. 다시 시작하면 적용됩니다.';

  @override
  String get fingerprintInputMethod => '입력기';

  @override
  String get fingerprintChineseInputTip =>
      '중국어 입력기입니다. 사이트는 읽을 수 없지만 이 컴퓨터에 설치된 프로그램은 모두 읽을 수 있습니다.';

  @override
  String get fingerprintOnlineInputTip =>
      '고위험: 단어를 추천하려고 인터넷에 연결하므로 입력한 내용이 제조사로 전송될 수 있습니다. 시스템 기본 입력기가 더 안전합니다.';

  @override
  String get fingerprintAdTracking => '맞춤형 광고';

  @override
  String get fingerprintAdTrackingTip =>
      '시스템이 사용자 정보를 바탕으로 광고를 고릅니다. 꺼도 광고 수는 줄지 않지만 맞춤으로 고르지는 않습니다.';

  @override
  String get fingerprintInterfaceLanguage => '인터페이스 언어';

  @override
  String get fingerprintInterfaceLanguageTip =>
      '사이트는 날짜 표기 방식으로 브라우저 메뉴의 언어를 알아낼 수 있습니다. 브라우저 설정에서 바꾸세요.';

  @override
  String get youAreHere => '현재 위치';

  @override
  String panelAppLabel(String name, String purpose) {
    return '$purpose $name';
  }

  @override
  String get panelAppPurposeWebsite => '웹사이트';

  @override
  String get panelAppPurposeDocker => '앱 상자';

  @override
  String get panelAppPurposeVnstat => '트래픽 통계';

  @override
  String get panelAppPurposeIperf3 => '속도 측정';

  @override
  String get panelAppPurposeHtop => '작업 관리자';

  @override
  String get panelAppPurposeFail2ban => '로그인 보호';

  @override
  String get panelAppPurposeCoding => 'AI 코딩';

  @override
  String get panelAppPurposeChat => 'AI 채팅';

  @override
  String get panelRouteGraph => '경로 지도';

  @override
  String get panelFiles => '파일';

  @override
  String get panelOpenInTerminal => '터미널에서 열기';

  @override
  String panelAppNotRunning(String name) {
    return '$name이(가) 실행 중이 아닙니다';
  }

  @override
  String get panelAppNotRunningTip => '시작하면 여기에서 보고 설정할 수 있습니다.';

  @override
  String panelAppUsesPorts(String ports) {
    return '설치하면 포트 $ports을(를) 사용합니다';
  }

  @override
  String get panelInstallPrepare => '준비';

  @override
  String get panelInstallFetch => '다운로드 및 설치';

  @override
  String get panelInstallFinish => '마무리';

  @override
  String get panelInstallBackground => '서버가 알아서 설치합니다. 이 창을 닫아도 계속됩니다.';

  @override
  String panelLogRecent(int count) {
    return '최근 $count줄, 아래로 갈수록 최신';
  }

  @override
  String get panelHermesSetup => '아직 설정되지 않았습니다';

  @override
  String get panelHermesSetupTip => '터미널의 안내에 따라 서비스 업체를 고르고 로그인하세요.';

  @override
  String get panelHermesSetupStart => '설정하기';

  @override
  String panelToolFailed(Object message) {
    return '서버의 프로그램이 이 작업을 마치지 못했습니다. 메시지: $message';
  }

  @override
  String get panelToolFailedSilently =>
      '서버의 프로그램이 이 작업을 마치지 못했고 이유도 알려 주지 않았습니다. 잠시 후 다시 시도하세요.';

  @override
  String get panelStateRefused =>
      '지금 상태에서는 할 수 없습니다. 새로 고쳐 최신 상태를 확인한 뒤 다시 시도하세요.';

  @override
  String get panelFileChangedElsewhere =>
      '파일을 연 뒤에 다른 곳에서 내용이 바뀌었습니다. 다시 열어 최신 내용을 확인한 뒤 수정하세요.';

  @override
  String get panelFileExists => '같은 이름의 파일이나 폴더가 이미 있습니다';

  @override
  String get panelFolderNotEmpty => '이 폴더에는 아직 내용이 있습니다';

  @override
  String get panelServerDiskFull => '서버 디스크가 가득 찼습니다. 공간을 비운 뒤 다시 시도하세요.';

  @override
  String get panelProtectedPath => '시스템이나 패널이 쓰는 항목이라 여기서 바꾸거나 삭제할 수 없습니다';

  @override
  String get panelProtectedProcess => '시스템이나 패널에 필요한 프로그램이라 여기서 종료할 수 없습니다';

  @override
  String get panelPortLocked =>
      '이 포트는 SSH, 패널, 라인 또는 인증서에 아직 필요해서 여기서 닫을 수 없습니다';

  @override
  String panelSiteConfigRejected(Object message) {
    return '웹사이트 설정이 검사를 통과하지 못해 원래대로 되돌렸습니다. 메시지: $message';
  }

  @override
  String get panelDomainInvalid => '도메인 형식이 아닙니다. blog.example.com처럼 입력하세요.';

  @override
  String get panelLocalFileUnreadable => '이 기기에 있는 파일을 읽을 수 없습니다';

  @override
  String get panelLocalFileUnwritable => '그 위치에 저장할 수 없습니다. 다른 폴더를 선택하세요.';

  @override
  String get panelLocalDiskFull => '이 기기의 저장 공간이 부족해 파일을 저장하지 못했습니다';

  @override
  String get panelAuditActionDockerStart => 'Docker 앱 시작';

  @override
  String get panelAuditActionDockerStop => 'Docker 앱 중지';

  @override
  String get panelAuditActionDockerRestart => 'Docker 앱 다시 시작';

  @override
  String get panelAuditActionDockerRemove => 'Docker 앱 삭제';

  @override
  String get panelAuditActionDockerImageRemove => 'Docker 이미지 삭제';

  @override
  String get panelAuditActionDockerPrune => 'Docker 저장 공간 정리';

  @override
  String get panelAuditActionSiteCreate => '웹사이트 추가';

  @override
  String get panelAuditActionSiteUpdate => '웹사이트 수정';

  @override
  String get panelAuditActionSiteDelete => '웹사이트 삭제';

  @override
  String get panelAuditActionSiteReload => '웹사이트 설정 다시 불러오기';

  @override
  String get panelAuditActionFileSave => '파일 저장';

  @override
  String get panelAuditActionFileUpload => '파일 업로드';

  @override
  String get panelAuditActionFileDownload => '파일 다운로드';

  @override
  String get panelAuditActionFileFolder => '폴더 만들기';

  @override
  String get panelAuditActionFileMove => '파일 이동 또는 이름 변경';

  @override
  String get panelAuditActionFileDelete => '파일 삭제';

  @override
  String get panelAuditActionFail2banUnban => '주소 차단 해제';

  @override
  String get panelAuditActionFail2banSettings => '무차별 대입 차단 설정 변경';

  @override
  String get panelAuditActionIperf3Listen => '속도 측정 대기';

  @override
  String get panelAuditActionIperf3Run => '속도 측정';

  @override
  String get panelAuditActionProcessEnd => '프로그램 종료';

  @override
  String get panelAuditActionBoostOn => '네트워크 가속 켜기';

  @override
  String get panelAuditActionBoostOff => '네트워크 가속 끄기';

  @override
  String get panelAuditActionAgentModel => 'AI 코딩 도우미 모델 변경';

  @override
  String get panelFileDenied => '서버 시스템이 거부했습니다. 디스크가 읽기 전용이거나 파일이 잠겨 있습니다';

  @override
  String get panelFileTooLarge => '파일은 하나에 최대 2GB까지 가능합니다';

  @override
  String get panelAuditActionFileMoveFail => '파일 이동이 도중에 실패';

  @override
  String get panelAuditActionFileDeleteFail => '파일 삭제가 도중에 실패';

  @override
  String get panelNeedsUpdate => 'Mintyx 업데이트가 필요합니다';

  @override
  String get panelBoostElsewhere => '이 가속은 패널 밖의 다른 곳에서도 설정되어 있습니다. 그곳에서 바꾸세요.';

  @override
  String get panelSiteExists => '이 도메인과 포트를 쓰는 웹사이트가 이미 있습니다';

  @override
  String get panelSiteHttpsNeedsDomain =>
      'HTTPS에는 Caddy와 이 서버를 가리키는 공개 도메인이 필요합니다';

  @override
  String get panelSiteTargetInvalid =>
      '이 주소나 폴더는 쓸 수 없습니다. 주소는 http://127.0.0.1:3000처럼, 폴더는 웹사이트 파일만 들어 있는 기존 폴더의 전체 경로로 입력하세요.';

  @override
  String get panelSpanUnderMinute => '1분 미만';

  @override
  String panelSpanMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count분',
    );
    return '$_temp0';
  }

  @override
  String panelSpanHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count시간',
    );
    return '$_temp0';
  }

  @override
  String panelSpanDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count일',
    );
    return '$_temp0';
  }

  @override
  String panelSpanWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count주',
    );
    return '$_temp0';
  }

  @override
  String panelSpanMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count개월',
    );
    return '$_temp0';
  }

  @override
  String panelSpanYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count년',
    );
    return '$_temp0';
  }

  @override
  String get panelDockerAppsHeading => '앱(컨테이너)';

  @override
  String get panelDockerImages => '설치 파일';

  @override
  String get panelDockerImagesHeading => '설치 파일(이미지)';

  @override
  String get panelDockerAppData => '앱 데이터';

  @override
  String get panelDockerCache => '설치 캐시';

  @override
  String get panelDockerSpace => '사용 공간';

  @override
  String get panelDockerSpaceCounting => '사용 공간을 계산하는 중…';

  @override
  String panelDockerTotal(int count) {
    return '총 $count개';
  }

  @override
  String panelDockerCanFree(String size) {
    return '$size 비울 수 있음';
  }

  @override
  String get panelDockerNothingToFree => '정리할 것이 없습니다';

  @override
  String get panelDockerClean => '정리';

  @override
  String get panelDockerCleaning => '정리하는 중…';

  @override
  String panelDockerCleanConfirm(String size) {
    return '최소 $size를 비웁니다. 어떤 앱도 쓰지 않는 설치 파일과 설치 캐시만 삭제하고, 앱과 데이터는 건드리지 않습니다.';
  }

  @override
  String panelDockerCleaned(String size) {
    return '$size를 비웠습니다';
  }

  @override
  String get panelCpu => '프로세서';

  @override
  String get panelDockerEmpty => '아직 앱이 없습니다';

  @override
  String get panelDockerEmptyTip => '터미널에서 설치한 앱이 여기에 나타납니다.';

  @override
  String get panelDockerImagesEmpty => '아직 설치 파일이 없습니다';

  @override
  String get panelDockerUnhealthy => '제대로 작동하지 않음';

  @override
  String get panelDockerWarming => '준비 중';

  @override
  String get panelDockerCrashed => '오류로 중지됨';

  @override
  String get panelDockerPaused => '일시 중지됨';

  @override
  String get panelDockerRestarting => '계속 다시 시작됨';

  @override
  String get panelDockerNeverRan => '시작한 적 없음';

  @override
  String get panelDockerRemoving => '삭제하는 중…';

  @override
  String get panelDockerBroken => '손상됨';

  @override
  String panelDockerUpFor(String span) {
    return '실행 시간: $span';
  }

  @override
  String panelDockerDownFor(String span) {
    return '중지 후 $span';
  }

  @override
  String panelDockerKilledFor(String span) {
    return '강제 중지 후 $span';
  }

  @override
  String panelDockerFailedFor(String span, int code) {
    return '중지 후 $span, 오류 코드 $code';
  }

  @override
  String panelDockerErrorCode(int code) {
    return '오류 코드 $code';
  }

  @override
  String get panelDockerSeeLog => '로그 보기';

  @override
  String panelDockerOpenPort(int port) {
    return '브라우저에서 포트 $port 열기';
  }

  @override
  String panelDockerInnerPort(int port) {
    return '포트 $port은 서버 안에서만 사용';
  }

  @override
  String panelDockerStopConfirm(String name) {
    return '“$name”을(를) 중지할까요? 다시 시작할 때까지 쓸 수 없습니다.';
  }

  @override
  String panelDockerDeleteConfirm(String name) {
    return '“$name”을(를) 삭제할까요? 안에 저장된 내용도 함께 사라지며, 다시 쓰려면 새로 설치해야 합니다. 밖에 따로 둔 데이터(볼륨)는 서버에 남습니다.';
  }

  @override
  String get panelDockerImageUnnamed => '이름 없는 이전 설치 파일';

  @override
  String panelDockerImageUsedBy(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '앱 $count개가 사용 중',
    );
    return '$_temp0';
  }

  @override
  String get panelDockerImageUnused => '쓰는 앱 없음';

  @override
  String get panelDockerImageInUse => '앱이 쓰고 있어 삭제할 수 없습니다';

  @override
  String get panelDockerImageNeeded => '앱이나 다른 설치 파일이 아직 필요로 합니다. 그것부터 삭제하세요.';

  @override
  String panelDockerImageDeleteConfirm(String name) {
    return '설치 파일 “$name”을(를) 삭제할까요? 다시 쓰려면 새로 내려받아야 하며, 직접 만든 것은 되돌릴 수 없습니다.';
  }

  @override
  String get panelPortsOpen => '열린 포트';

  @override
  String get panelPortsAllOpen => '모든 포트가 열려 있습니다';

  @override
  String get panelPortsAllOpenTip => '켜져 있는 방화벽을 찾지 못했습니다.';

  @override
  String get panelPortsNone => '열린 포트가 없습니다';

  @override
  String get panelPortsTip => '서비스 업체 웹사이트에도 방화벽(보안 그룹)이 있으면 거기서도 열어야 합니다.';

  @override
  String get panelPortOpen => '포트 열기';

  @override
  String get panelPortClose => '닫기';

  @override
  String panelPortCloseConfirm(String port) {
    return '포트 $port을(를) 닫을까요? 이 포트를 쓰는 소프트웨어에 밖에서 연결할 수 없게 됩니다.';
  }

  @override
  String get panelPortForSsh => '서버 원격 로그인(SSH)에 필요';

  @override
  String get panelPortForPanel => '패널에 필요';

  @override
  String panelPortForLine(String name) {
    return '라인 “$name”이(가) 사용 중';
  }

  @override
  String panelPortForStoppedLine(String name) {
    return '라인 “$name”용, 지금은 꺼짐';
  }

  @override
  String get panelPortForCertificate => '인증서 자동 갱신에 필요';

  @override
  String get panelPortForRule => '추가 조건이 있어 터미널에서만 변경';

  @override
  String get panelPortKindTip => '잘 모르겠으면 “TCP 및 UDP”를 고르세요.';

  @override
  String get panelBoost => '네트워크 가속';

  @override
  String get panelBoostTip => '먼 거리 전송을 빠르게 합니다. 보통 켜 두면 됩니다.';

  @override
  String get panelBoostUnsupported => '이 서버의 시스템은 지원하지 않습니다.';

  @override
  String panelMonthName(String month) {
    return '$month월';
  }

  @override
  String panelMonthOfYear(String month, int year) {
    return '$year년 $month월';
  }

  @override
  String panelDayOfMonth(String month, int day) {
    return '$month월 $day일';
  }

  @override
  String get panelTrafficToday => '오늘';

  @override
  String get panelTrafficMonth => '이번 달';

  @override
  String get panelTrafficTotal => '전체';

  @override
  String panelTrafficForecast(String size) {
    return '이대로면 월말에 약 $size';
  }

  @override
  String get panelTrafficUsed => '사용량';

  @override
  String get panelTraffic24Hours => '24시간';

  @override
  String get panelTraffic30Days => '30일';

  @override
  String get panelTraffic12Months => '12개월';

  @override
  String panelTrafficSum(String size) {
    return '모두 $size';
  }

  @override
  String get panelTrafficEmpty => '기록을 시작하는 중';

  @override
  String get panelTrafficEmptyTip => '방금 설치했습니다. 몇 분 뒤에 나옵니다.';

  @override
  String get panelTrafficPaused => '멈춰 있어 새 트래픽은 기록되지 않습니다';

  @override
  String get panelTrafficNicInternet => '인터넷용';

  @override
  String get panelTrafficNicDocker => 'Docker 내부';

  @override
  String get panelTrafficNicTunnel => '터널';

  @override
  String get panelTrafficNicVirtual => '가상 머신용';

  @override
  String get panelTrafficNicOther => '기타';

  @override
  String get panelTrafficPlan => '월 요금제';

  @override
  String get panelTrafficPlanTip => '매달 쓸 수 있는 양을 넣으면 남은 양이 보입니다.';

  @override
  String get panelTrafficPlanSet => '요금제 입력';

  @override
  String get panelTrafficPlanLeft => '남음';

  @override
  String get panelTrafficPlanOver => '초과';

  @override
  String get panelTrafficPlanEnough => '이대로면 초기화까지 충분합니다';

  @override
  String panelTrafficPlanRunsOut(String date) {
    return '이대로면 $date쯤 다 씁니다';
  }

  @override
  String get panelTrafficPlanGone => '이번 달 요금제를 다 썼습니다';

  @override
  String panelTrafficPlanSince(String date) {
    return '$date부터 기록했습니다. 그 전에 쓴 양은 빠져 있습니다';
  }

  @override
  String get panelTrafficPlanSize => '월 제공량';

  @override
  String get panelTrafficPlanUnit => '단위';

  @override
  String get panelTrafficPlanCounts => '계산 방식';

  @override
  String get panelTrafficPlanBoth => '양쪽';

  @override
  String get panelTrafficPlanUpload => '업로드만';

  @override
  String get panelTrafficPlanFormTip =>
      '모두 서버 업체의 요금제 페이지에 나와 있습니다. 이 기기에만 저장됩니다.';

  @override
  String get panelSpeedServers => '내 서버';

  @override
  String get panelSpeedElsewhere => '다른 주소';

  @override
  String get panelSpeedHere => '이 서버';

  @override
  String get panelSpeedThere => '상대';

  @override
  String get panelSpeedStart => '측정 시작';

  @override
  String get panelSpeedAgain => '다시 측정';

  @override
  String get panelSpeedPreparing => '준비 중…';

  @override
  String get panelSpeedDown => '다운로드 측정 중';

  @override
  String get panelSpeedUp => '업로드 측정 중';

  @override
  String panelSpeedSecondsLeft(int count) {
    return '약 $count초 남음';
  }

  @override
  String get panelSpeedAlmost => '거의 다 됐습니다';

  @override
  String panelSpeedVideos(int count) {
    return 'HD 영상 약 $count개를 동시에 볼 수 있습니다';
  }

  @override
  String get panelSpeedVideosNone => 'HD 영상은 끊길 수 있습니다';

  @override
  String get panelSpeedEverySecond => '초마다의 속도';

  @override
  String get panelSpeedRecent => '최근 측정';

  @override
  String get panelSpeedAlone => '서버가 이 한 대뿐입니다';

  @override
  String get panelSpeedAloneTip => '서버를 하나 더 추가하면 두 대 사이의 속도를 잴 수 있습니다.';

  @override
  String get panelSpeedUseAddress => '주소로 측정';

  @override
  String panelSpeedPeerMissing(String name) {
    return '「$name」에 측정 프로그램이 없습니다';
  }

  @override
  String get panelSpeedPeerMissingTip => '두 서버 모두 설치되어 있어야 합니다.';

  @override
  String get panelSpeedPeerInstall => '설치하기';

  @override
  String panelSpeedPeerInstalling(String name) {
    return '「$name」에 설치 중…';
  }

  @override
  String panelSpeedPeerOutdated(String name) {
    return '「$name」의 Mintyx가 오래되어 측정할 수 없습니다';
  }

  @override
  String panelSpeedPeerOffline(String name) {
    return '「$name」에 연결할 수 없습니다';
  }

  @override
  String get panelSpeedFailed => '측정하지 못했습니다';

  @override
  String get panelSpeedRefused => '상대가 기다리고 있지 않습니다';

  @override
  String get panelSpeedRefusedTip => '먼저 그 컴퓨터에서 iPerf3를 연 다음 다시 해 보세요.';

  @override
  String get panelSpeedBlocked => '상대에 연결되지 않습니다';

  @override
  String panelSpeedBlockedServerTip(String name) {
    return '「$name」 업체의 방화벽이 막고 있는 것 같습니다. 업체 웹사이트에서 TCP 포트 20000–32767을 허용한 뒤 다시 해 보세요.';
  }

  @override
  String get panelSpeedBlockedAddressTip =>
      '주소와 포트를 확인하세요. 상대 방화벽도 이 포트를 허용해야 합니다.';

  @override
  String get panelSpeedBusy => '상대가 다른 측정을 하고 있습니다';

  @override
  String get panelSpeedJobBusy => '지난 측정이 아직 끝나지 않았습니다';

  @override
  String get panelSpeedBusyTip => '30초쯤 뒤에 다시 해 보세요.';

  @override
  String get panelSpeedUnknownHost => '주소를 찾을 수 없습니다';

  @override
  String get panelSpeedUnknownHostTip => '오타가 없는지 확인하세요.';

  @override
  String get panelSpeedSelf => '바로 이 서버입니다';

  @override
  String get panelSpeedSelfTip => '다른 컴퓨터로 측정하세요.';

  @override
  String get panelSiteAdd => '웹사이트 추가';

  @override
  String get panelSiteEdit => '웹사이트 수정';

  @override
  String get panelSiteDelete => '웹사이트 삭제';

  @override
  String panelSiteDeleteTip(String name) {
    return '$name을(를) 삭제할까요? 방문자는 바로 열 수 없게 됩니다. 웹페이지 파일과 뒤의 서비스는 그대로 남습니다.';
  }

  @override
  String get panelSiteEmpty => '아직 웹사이트가 없습니다';

  @override
  String get panelSiteKindProxy => '이 서버의 서비스로 연결';

  @override
  String get panelSiteKindProxyTip => 'Docker에 설치한 블로그 등';

  @override
  String get panelSiteKindStatic => '폴더 안의 웹페이지 보여 주기';

  @override
  String get panelSiteKindStaticTip => '만들어 둔 홈페이지 등';

  @override
  String panelSiteToPort(int port) {
    return '이 서버의 $port번 포트로 연결';
  }

  @override
  String panelSiteToAddress(String address) {
    return '$address(으)로 연결';
  }

  @override
  String panelSiteFromFolder(String path) {
    return '$path 안의 웹페이지 표시';
  }

  @override
  String get panelSiteHandmade => '직접 쓴 설정';

  @override
  String get panelSiteAnyDomain => '모든 도메인';

  @override
  String panelSiteDomainTip(String address) {
    return '먼저 도메인을 산 곳에서 도메인이 이 서버($address)를 가리키게 하세요. 도메인이 없으면 서버 IP를 입력하세요.';
  }

  @override
  String get panelSiteTarget => '서비스 포트';

  @override
  String get panelSiteTargetTip =>
      '서비스가 쓰는 포트를 입력하세요. 예: 3000. 다른 기기에 있으면 http://192.168.1.8:3000처럼 전체 주소를 입력하세요.';

  @override
  String get panelSiteTargetSelf =>
      '웹사이트 자신의 포트라서 방문자가 계속 맴돌게 됩니다. 서비스가 쓰는 포트를 입력하세요.';

  @override
  String get panelSiteFolder => '웹페이지 폴더';

  @override
  String get panelSiteFolderTip => '/var/www/blog처럼 전체 경로를 입력하세요.';

  @override
  String get panelSiteFolderMissing => '서버에 이 폴더가 없습니다.';

  @override
  String panelSiteFolderDenied(String name) {
    return '$name이(가) 이 폴더를 열 권한이 없습니다. /var/www 안의 폴더 등 다른 폴더를 고르세요.';
  }

  @override
  String get panelSiteFolderPrivate =>
      '이 폴더에는 공개하면 안 되는 것이 있을 수 있습니다. /srv/blog 등 다른 폴더를 고르세요.';

  @override
  String get panelSiteFolderUse => '이 폴더 사용';

  @override
  String get panelSiteFolderUp => '상위 폴더';

  @override
  String get panelSiteFolderNone => '이 안에는 폴더가 없습니다';

  @override
  String get panelSiteHttps => '자동 암호화(https)';

  @override
  String get panelSiteHttpsTip =>
      '도메인이 이미 이 서버를 가리키고 있어야 합니다. 인증서는 자동으로 발급되고 갱신됩니다.';

  @override
  String get panelSiteVisitorPort => '방문자용 포트';

  @override
  String get panelSitePort443 =>
      '443은 암호화된 웹사이트용입니다. 암호화하지 않으면 80 같은 다른 포트를 쓰세요.';

  @override
  String get panelSitePort80 =>
      '80은 암호화하지 않는 웹사이트용입니다. 암호화된 웹사이트는 보통 443을 씁니다.';

  @override
  String panelSitePortLine(int port, String name) {
    return '$port번 포트는 라인 “$name”이(가) 쓰고 있습니다.';
  }

  @override
  String panelSitePortProgram(int port, String name) {
    return '$port번 포트는 $name이(가) 사용 중입니다.';
  }

  @override
  String panelSitePortMixed(int port) {
    return '$port번 포트에 이미 다른 웹사이트가 있습니다. 암호화한 것과 안 한 것은 같은 포트를 쓸 수 없습니다.';
  }

  @override
  String get panelSitePortChange => '다른 포트를 써 보세요.';

  @override
  String get panelSitePort8443 =>
      '대신 8443을 쓰면 됩니다. 주소 끝에 :8443이 붙고, 서버 방화벽에서도 허용해야 합니다.';

  @override
  String panelSiteHttpsNeeds80(String name) {
    return '자동 암호화에는 80번 포트도 필요한데 $name이(가) 쓰고 있습니다. 먼저 비워 주세요.';
  }

  @override
  String get panelSiteEncrypted => '암호화';

  @override
  String get panelSiteCheck => '설정 검사';

  @override
  String get panelSiteCheckOk => '정상';

  @override
  String get panelSiteCheckBad => '오류 있음';

  @override
  String get panelSiteConfigBroken => '웹사이트 설정에 오류가 있습니다';

  @override
  String get panelSiteConfigBrokenTip =>
      '문제가 있는 웹사이트를 고치거나 삭제해야 새로 추가할 수 있습니다.';

  @override
  String get panelSiteConfigEnv => 'Caddy 설정에 환경 변수가 쓰여 여기서는 보기만 할 수 있습니다.';

  @override
  String get panelSiteReload => '다시 불러오기';

  @override
  String get panelSiteReloadTip =>
      '설정 파일을 직접 고친 뒤 누르면 적용됩니다. 방문자 연결은 끊기지 않습니다.';

  @override
  String get panelSiteReloaded => '다시 불러왔습니다';

  @override
  String get panelSiteStoppedTip =>
      '지금은 웹사이트가 모두 열리지 않습니다. 시작해야 추가하거나 수정할 수 있습니다.';

  @override
  String get panelSiteVisits => '최근 방문';

  @override
  String get panelSiteVisitsUnit => '회';

  @override
  String get panelSiteVisitOk => '정상 열림';

  @override
  String get panelSiteVisitMoved => '다른 주소로 이동';

  @override
  String get panelSiteVisitMissing => '없거나 거부됨';

  @override
  String get panelSiteVisitFailed => '웹사이트 오류';

  @override
  String get panelAgentStart => '시작하기';

  @override
  String get panelAgentFolder => '어느 폴더에서 열까요?';

  @override
  String get panelAgentPickFolder => '폴더 선택';

  @override
  String get panelAgentFolderGone => '이 폴더가 없어졌습니다. 다른 폴더를 선택하세요.';

  @override
  String get panelAgentSignInTitle => '먼저 로그인하세요';

  @override
  String panelAgentStepStart(String signIn) {
    return '아래 ‘$signIn’을 누릅니다';
  }

  @override
  String get panelAgentStepOpen => '터미널에 나온 링크를 눌러 웹페이지에서 로그인합니다';

  @override
  String get panelAgentStepPaste => '웹페이지에 나온 코드를 터미널에 붙여 넣고 Enter를 누릅니다';

  @override
  String get panelAgentStepEnter => '터미널에 나온 코드를 웹페이지에 입력합니다';

  @override
  String get panelAgentDeviceCode => '처음 로그인하기 전에 ChatGPT에서 이 설정을 켜세요';

  @override
  String get panelAgentSecurity => '보안';

  @override
  String get panelAgentDeviceCodeSwitch => '기기 코드 로그인';

  @override
  String get panelAgentDeviceCodeOpen => '열기';

  @override
  String get panelAgentWaiting => '로그인하면 자동으로 바뀝니다';

  @override
  String get panelAgentSignedIn => '로그인됨';

  @override
  String panelAgentSignedInDone(String name) {
    return '$name에 로그인했습니다';
  }

  @override
  String panelAgentSignedOutDone(String name) {
    return '$name에서 로그아웃했습니다';
  }

  @override
  String get panelAgentUnknown => '로그인 상태를 확인하지 못했습니다';

  @override
  String panelAgentPlan(String plan) {
    return '$plan 요금제';
  }

  @override
  String get panelAgentPlanApi => 'API 키, 사용한 만큼 결제';

  @override
  String get panelAgentPlanChatgpt => 'ChatGPT 계정';

  @override
  String panelAgentSignOutConfirm(String name) {
    return '$name에서 로그아웃할까요? 다시 쓰려면 새로 로그인해야 합니다.';
  }

  @override
  String get panelAgentModel => '모델';

  @override
  String get panelAgentModelTip => '기본값이면 충분합니다';

  @override
  String panelAgentModelSaved(String model) {
    return '다음에 열 때부터 $model 모델을 씁니다';
  }

  @override
  String get panelAgentModelRefused =>
      '여기서는 설정 파일을 바꿀 수 없습니다. 터미널에서 열고 /model을 입력하세요.';

  @override
  String get panelAgentModelHardest => '가장 어려운 작업용';

  @override
  String get panelAgentModelCoding => '코딩과 복잡한 작업용';

  @override
  String get panelAgentModelDaily => '일상 작업용';

  @override
  String get panelAgentModelQuick => '빠르고 경제적';

  @override
  String get panelAgentModelSimple => '가장 빠름, 간단한 작업용';

  @override
  String get panelAgentModelRepeat => '반복되는 작은 작업용';

  @override
  String get panelAgentModelPlan => 'Opus가 계획하고 Sonnet이 작업';

  @override
  String get panelBanOn => '보호 중';

  @override
  String get panelBanOff => '보호하지 않음';

  @override
  String get panelBanOffTip => '실행 중이지만 SSH 로그인을 지키지 않습니다. 위의 ‘다시 시작’을 눌러 보세요.';

  @override
  String panelBanRule(int tries, String window, String time) {
    return '$window 안에 $tries번 틀리면 $time 동안 차단';
  }

  @override
  String panelBanRuleForever(int tries, String window) {
    return '$window 안에 $tries번 틀리면 계속 차단';
  }

  @override
  String get panelBanNow => '현재 차단 중';

  @override
  String get panelBanTotal => '누적 차단';

  @override
  String get panelBanSinceStart => '마지막 시작 이후';

  @override
  String panelBanWatching(int count) {
    return '주소 $count개 주시 중';
  }

  @override
  String get panelBanDaily => '하루 차단 횟수';

  @override
  String get panelBanList => '차단된 주소';

  @override
  String get panelBanListEmpty => '지금은 차단된 주소가 없습니다';

  @override
  String panelBanUntil(String time) {
    return '$time 후 해제';
  }

  @override
  String get panelBanUntilSoon => '곧 해제';

  @override
  String get panelBanUntilForever => '계속 차단';

  @override
  String get panelBanRelease => '해제';

  @override
  String panelBanReleased(String ip) {
    return '$ip 차단을 해제했습니다';
  }

  @override
  String get panelBanTries => '몇 번 틀리면 차단할지';

  @override
  String panelBanTimes(int count) {
    return '$count번';
  }

  @override
  String get panelBanWindow => '함께 세는 시간';

  @override
  String get panelBanLength => '얼마나 차단할지';

  @override
  String get panelBanForever => '계속';

  @override
  String get panelBanForeverTip => '본인이 틀려도 계속 차단됩니다. 먼저 아래에 본인 주소를 추가하세요.';

  @override
  String get panelBanAllowed => '절대 차단하지 않을 주소';

  @override
  String get panelBanAddMine => '내 현재 주소 추가';

  @override
  String get panelBanAddAddress => '주소 추가';

  @override
  String get panelBanAddressInvalid => 'IP 주소를 입력하세요. 예: 203.0.113.5';

  @override
  String get panelBanAddressListed => '이미 포함된 주소입니다';

  @override
  String panelBanAllowedFull(int count) {
    return '주소는 최대 $count개입니다';
  }

  @override
  String get panelBanLocked => '여기서는 볼 수만 있습니다';

  @override
  String get panelBanLockedTip =>
      '여기서 설치할 때 만든 설정이 아니거나 누군가 직접 수정했습니다. 터미널에서만 바꿀 수 있습니다.';

  @override
  String get panelBanPort => 'SSH 로그인을 지키지 못하고 있습니다';

  @override
  String panelBanPortTip(String actual, String guarded) {
    return '로그인은 포트 $actual을(를) 쓰지만 지금 지키는 포트는 $guarded입니다.';
  }

  @override
  String get panelBanPortFix => '지키도록 고치기';

  @override
  String get panelBanSaved => '변경했습니다';

  @override
  String get panelBanSaving => '변경 중…';

  @override
  String get panelProcessName => '프로그램';

  @override
  String get panelProcessRolePanel => '패널';

  @override
  String get panelProcessRoleProxy => '프록시 코어';

  @override
  String get panelProcessRoleSsh => 'SSH 로그인';

  @override
  String get panelProcessKeepSystem => '서버가 이것으로 동작하므로 끝낼 수 없습니다.';

  @override
  String get panelProcessKeepPanel => '이 창이 이것을 통해 표시되므로 끝낼 수 없습니다.';

  @override
  String get panelProcessKeepProxy => '라인이 이것으로 동작합니다. 멈추려면 ‘라인’에서 끄세요.';

  @override
  String get panelProcessKeepSsh => '끝내면 서버에 로그인할 수 없게 되므로 끝낼 수 없습니다.';

  @override
  String get panelProcessKernel => '시스템 커널';

  @override
  String panelProcessKernelTasks(int count) {
    return '백그라운드 작업 $count개';
  }

  @override
  String get panelProcessEnd => '끝내기';

  @override
  String get panelProcessKill => '강제로 끝내기';

  @override
  String panelProcessEndAsk(String name) {
    return '‘$name’을(를) 끝낼까요?';
  }

  @override
  String get panelProcessEndTip => '하던 일이 멈추고, 이것에 의존하는 것도 쓸 수 없게 됩니다.';

  @override
  String panelProcessKillAsk(String name) {
    return '‘$name’을(를) 강제로 끝낼까요?';
  }

  @override
  String get panelProcessKillTip => '저장할 틈 없이 닫히므로 저장하지 않은 데이터는 사라집니다.';

  @override
  String get panelProcessEnding => '끝내는 중…';

  @override
  String get panelProcessStuck => '아직 끝나지 않았습니다';

  @override
  String panelProcessEnded(String name) {
    return '‘$name’을(를) 끝냈습니다';
  }

  @override
  String get panelProcessPid => '번호';

  @override
  String get panelProcessInit => '모든 것을 시작하는 관리자';

  @override
  String get panelProcessLog => '시스템 로그';

  @override
  String get panelProcessLogin => '로그인 관리';

  @override
  String get panelProcessHardware => '하드웨어 관리';

  @override
  String get panelProcessResolver => '도메인 조회';

  @override
  String get panelProcessNetwork => '네트워크 연결';

  @override
  String get panelProcessClock => '시간 맞춤';

  @override
  String get panelProcessBus => '프로그램 간 통신';

  @override
  String get panelProcessTimer => '예약 작업';

  @override
  String get panelProcessConsole => '본체 로그인 화면';

  @override
  String get panelProcessRights => '권한 관리';

  @override
  String get panelProcessUpdate => '소프트웨어 설치와 업데이트';

  @override
  String get panelProcessFirewall => '방화벽';

  @override
  String get panelProcessMail => '이메일';

  @override
  String get panelProcessDatabase => '데이터베이스';

  @override
  String get panelProcessScript => '스크립트';

  @override
  String get panelProcessShell => '명령줄';

  @override
  String get panelProcessTransfer => '파일 전송';

  @override
  String get panelProcessShare => '파일 공유';

  @override
  String get panelProcessDownload => '다운로드';

  @override
  String get panelProcessBackup => '백업과 압축';

  @override
  String get panelProcessVideo => '동영상 변환';

  @override
  String get panelProcessPhotos => '사진 앨범';

  @override
  String get panelProcessMedia => '영상과 음악';

  @override
  String get panelProcessCode => '코드 저장소';

  @override
  String get panelProcessVpn => '가상 사설망';

  @override
  String get panelProcessTunnel => '외부 연결 터널';

  @override
  String get panelProcessMonitor => '서버 모니터링';

  @override
  String get panelProcessHoster => '호스팅 업체 도구';

  @override
  String get panelProcessDisk => '디스크 관리';

  @override
  String get panelProcessMiner => '채굴 바이러스일 수 있음';

  @override
  String get panelDockerAppFiles => '앱 자체';

  @override
  String get panelAgentFolderNameInvalid => '이름에 ‘/’를 넣거나 ‘.’으로 시작할 수 없습니다.';

  @override
  String get panelRouteTidy => '정렬';

  @override
  String get panelRouteShowAll => '전체 보기';

  @override
  String get panelRouteZoomIn => '확대';

  @override
  String get panelRouteZoomOut => '축소';

  @override
  String get panelRouteDragHint => '점을 출구로 끌어다 놓으면 그 출구로 나갑니다';

  @override
  String get panelRouteTapHint => '라인을 누른 다음 출구를 누르세요';

  @override
  String get panelRouteTapTargetHint => '이제 보낼 곳을 누르세요';

  @override
  String panelRouteLineOffTip(String name) {
    return '‘$name’을(를) 사용 중인 기기의 연결이 끊어집니다.';
  }

  @override
  String get panelFilesHome => '홈';

  @override
  String get panelFilesConfig => '시스템 설정';

  @override
  String get panelFilesDisk => '전체 디스크';

  @override
  String get panelFilesKindFolder => '폴더';

  @override
  String get panelFilesKindConfig => '설정 파일';

  @override
  String get panelFilesKindCode => '코드';

  @override
  String get panelFilesKindVideo => '동영상';

  @override
  String get panelFilesKindAudio => '음악';

  @override
  String get panelFilesKindArchive => '압축 파일';

  @override
  String get panelFilesKindDocument => '문서';

  @override
  String get panelFilesKindSheet => '스프레드시트';

  @override
  String get panelFilesKindKey => '키 또는 인증서';

  @override
  String get panelFilesKindData => '데이터';

  @override
  String get panelFilesKindProgram => '프로그램';

  @override
  String get panelFilesKindLink => '바로가기';

  @override
  String get panelFilesKindSpecial => '시스템 전용';

  @override
  String get panelFilesNobody => '아무도 안 됨';

  @override
  String get panelFilesOwnerOnly => '소유자만';

  @override
  String get panelFilesOwnerGroup => '소유자와 그룹';

  @override
  String get panelFilesEveryone => '모두';

  @override
  String get panelFilesNameInvalid => '사용할 수 없는 이름입니다';

  @override
  String get panelFilesNameSlash => '이름에 “/”는 쓸 수 없습니다';

  @override
  String get panelFilesNameLong => '이름이 너무 깁니다';

  @override
  String get panelFilesChanged => '수정한 시간';

  @override
  String get panelFilesSize => '크기';

  @override
  String get panelFilesUpload => '업로드';

  @override
  String get panelFilesDownload => '다운로드';

  @override
  String get panelFilesNewFolder => '새 폴더';

  @override
  String get panelFilesForward => '앞으로';

  @override
  String get panelFilesBackward => '뒤로';

  @override
  String get panelFilesShowHidden => '숨긴 파일 표시';

  @override
  String get panelFilesMoveTo => '이동…';

  @override
  String get panelFilesCopyPath => '경로 복사';

  @override
  String get panelFilesDetails => '정보';

  @override
  String get panelFilesEmpty => '아직 아무것도 없습니다';

  @override
  String get panelFilesOnlyHidden => '숨긴 파일만 있습니다';

  @override
  String get panelFilesGone => '이 폴더가 없습니다';

  @override
  String panelFilesTooMany(int count) {
    return '항목이 많아 처음 $count개만 표시합니다';
  }

  @override
  String get panelFilesReadOnly => '시스템이 쓰는 곳이라 볼 수만 있습니다';

  @override
  String get panelFilesSystemItem => '서버에 꼭 필요해서 이름을 바꾸거나 옮기거나 지울 수 없습니다';

  @override
  String panelFilesDeleteTitle(String name) {
    return '“$name”을(를) 삭제할까요?';
  }

  @override
  String get panelFilesDeleteFile => '삭제하면 되돌릴 수 없습니다.';

  @override
  String get panelFilesDeleteLink => '바로가기만 지워지고 원본은 그대로 남습니다.';

  @override
  String panelFilesDeleteFolder(int count) {
    return '안에 있는 $count개도 함께 지워지며 되돌릴 수 없습니다.';
  }

  @override
  String panelFilesDeleteFolderMany(int count) {
    return '안에 있는 $count개 이상도 함께 지워지며 되돌릴 수 없습니다.';
  }

  @override
  String get panelFilesDeleteEmpty => '비어 있습니다.';

  @override
  String get panelFilesMoveInside => '자기 자신 안으로는 옮길 수 없습니다';

  @override
  String get panelFilesMoveSlow => '옮길 것이 많아 서버가 아직 옮기는 중입니다. 잠시 뒤 새로 고침하세요';

  @override
  String get panelFilesCannotOpen => '이 종류의 파일은 여기서 열 수 없습니다. 내려받아서 볼까요?';

  @override
  String get panelFilesTooLargeToOpen => '파일이 너무 커서 여기서 열 수 없습니다. 내려받아서 볼까요?';

  @override
  String get panelFilesSpecialItem => '시스템 전용이라 열어 볼 내용이 없습니다';

  @override
  String panelFilesUploadTaken(String name) {
    return '“$name”이(가) 이미 있습니다.';
  }

  @override
  String panelFilesUploadTakenMany(int count) {
    return '$count개의 이름이 이미 있습니다.';
  }

  @override
  String get panelFilesDropFolder =>
      '폴더는 그대로 올릴 수 없습니다. 파일 하나로 압축한 뒤 끌어다 놓으세요.';

  @override
  String get panelFilesDropShortcut => '바로가기입니다. 원본 파일을 끌어다 놓으세요.';

  @override
  String get panelFilesDropMissing => '파일이 원래 위치에 없습니다.';

  @override
  String panelFilesDropSkipped(int count) {
    return '$count개는 올리지 않았습니다. 일반 파일만 올릴 수 있습니다.';
  }

  @override
  String get panelFilesKeepBoth => '이름 바꿔 올리기';

  @override
  String get panelFilesWaiting => '대기 중';

  @override
  String get panelFilesInterrupted =>
      '도중에 연결이 끊겼습니다. 덜 전송된 파일은 남지 않으며, 다시 연결되면 처음부터 전송합니다.';

  @override
  String get panelFilesCancelled => '취소했습니다. 덜 전송된 파일은 남지 않습니다.';

  @override
  String get panelFilesUploaded => '업로드했습니다';

  @override
  String get panelFilesDownloaded => '다운로드했습니다';

  @override
  String get panelFilesShowInFolder => '폴더 열기';

  @override
  String get panelFilesPhoneTooLarge =>
      '파일이 너무 커서 휴대폰에서는 받을 수 없습니다. 컴퓨터에서 내려받으세요.';

  @override
  String get panelFilesLocation => '위치';

  @override
  String get panelFilesOwner => '소유자';

  @override
  String get panelFilesWhoReads => '볼 수 있는 사람';

  @override
  String get panelFilesWhoWrites => '바꿀 수 있는 사람';

  @override
  String get panelFilesPointsTo => '가리키는 곳';

  @override
  String get panelFilesInside => '들어 있는 것';

  @override
  String get panelFilesEdited => '아직 저장하지 않았습니다';

  @override
  String get panelFilesEditConflict => '편집하는 동안 다른 곳에서 이 파일이 바뀌었습니다.';

  @override
  String get panelFilesEditGone => '편집하는 동안 다른 곳에서 이 파일이 삭제되었습니다.';

  @override
  String get panelFilesReload => '다시 불러오기';

  @override
  String get panelFilesOverwrite => '내 것으로 덮어쓰기';

  @override
  String get panelFilesTextTooLarge => '글자가 너무 많습니다. 여기서는 1 MB까지 저장할 수 있습니다.';

  @override
  String get panelFilesSaveTip => '저장하면 서버의 이 파일이 바로 수정한 내용으로 바뀝니다.';

  @override
  String get panelReachShort => '중국 접속성';

  @override
  String get panelAccountShort => '계정 및 보안';

  @override
  String get panelHermesGatewayStopConfirm =>
      '채팅 앱 자동 답장을 중지할까요? 다시 시작할 때까지 서버를 재부팅해도 켜지지 않습니다.';

  @override
  String get panelHermesGatewayConnect => '채팅 앱 연결';

  @override
  String panelHermesGatewayElsewhere(String account) {
    return '채팅 앱을 연결하려면 서버에 $account 계정으로 로그인해 hermes gateway setup을 실행하세요. 그 계정이 직접 실행한 서비스는 여기에 표시되지 않습니다.';
  }

  @override
  String get panelFilesDiscard => '저장 안 함';

  @override
  String get panelHermesProviderChange => '변경';

  @override
  String panelHermesModelElsewhere(String account) {
    return '모델만 바뀝니다. 제공자를 바꾸려면 서버에 $account 계정으로 로그인해 hermes model을 실행하세요.';
  }

  @override
  String panelClockTime(String time, String half) {
    return '$half $time';
  }

  @override
  String panelServerPortBusy(String port) {
    return '다른 프로그램이 포트 $port을(를) 쓰고 있습니다. 그 프로그램을 멈춘 뒤 다시 시도하세요.';
  }

  @override
  String get panelTrafficPlanResetDay => '매월 초기화일';

  @override
  String panelUsageAbout(String used, String quota) {
    return '약 $used / $quota';
  }

  @override
  String get panelSpeedCosts => '데이터를 조금 씁니다';

  @override
  String panelSpeedCost(String size) {
    return '이번에 약 $size 썼습니다';
  }

  @override
  String get guardTunnelDesc =>
      '연결된 동안 트래픽은 터널을 통과합니다. 킬 스위치가 없으면 연결이 끊기거나 오류가 난 뒤 직접 나갑니다.';

  @override
  String get systemLockdown => '킬 스위치';

  @override
  String get systemLockdownOff => '킬 스위치가 꺼져 있음';

  @override
  String get systemLockdownDesc =>
      'Android의 VPN 설정에서 Myntra의 ‘연결 유지 VPN’과 ‘VPN 없는 연결 차단’을 켜세요. 터널이 끊겨도 트래픽이 직접 나가지 않습니다.';

  @override
  String get tunnelLockdownDesc =>
      '터널이 끊기면 다시 연결될 때까지 트래픽을 막고, 직접 연결로 내보내지 않습니다. 로컬 네트워크, 통화, 푸시 알림은 영향을 받지 않습니다.';

  @override
  String get openVpnSettings => 'VPN 설정 열기';

  @override
  String get aiOnAndroid => 'Android 휴대전화에서 AI 앱 사용은 권장하지 않습니다. 계정이 정지될 수 있습니다';

  @override
  String get aiOnAndroidDesc =>
      'Android 휴대전화에서 Claude, ChatGPT 같은 AI 앱을 사용하는 것은 권장하지 않습니다. 계정 정지 등의 문제가 생길 수 있습니다.\n\nAndroid 앱은 휴대전화의 언어, 시간대, SIM 통신사와 국가를 읽을 수 있고 VPN이 켜져 있는 것도 알 수 있습니다. Myntra는 이를 바꾸거나 숨길 수 없습니다. 출구 IP와 맞지 않으면 계정이 제한되거나 정지될 수 있습니다.\n\nAI 앱은 컴퓨터에서 사용하세요.';

  @override
  String get fingerprintRoots => '루트 인증서';

  @override
  String fingerprintRootsAdded(Object count) {
    return '$count개 추가됨';
  }

  @override
  String get fingerprintRootChannel => '학술 채널';

  @override
  String get fingerprintRootsForWeb => '웹사이트에 사용 가능';

  @override
  String get fingerprintRootsForOther => 'Wi-Fi 로그인 등에만 사용';

  @override
  String get fingerprintRootChannelTip =>
      '고위험: 이 컴퓨터가 중국 학술 접속 채널(scholar.edu.cn)의 루트 인증서를 신뢰합니다. 이 채널을 거치는 통신은 페이지 내용과 비밀번호까지 상대방이 복호화할 수 있습니다. 삭제하고, 채널 전용 브라우저에서 계정에 로그인하지 마세요.';

  @override
  String get fingerprintRootBrowserTip =>
      '고위험: 중국 학술 접속 채널(scholar.edu.cn)의 전용 브라우저가 설치되어 있으며, 채널의 인증서를 처음부터 신뢰합니다. 여기서 연 페이지는 비밀번호까지 복호화될 수 있으니 계정에 로그인하지 마세요.';

  @override
  String get fingerprintRootWebTip =>
      '시스템에 기본으로 들어 있던 인증서가 아닙니다. 이 인증서의 키를 가진 사람은 어떤 사이트로든 위장해 거기서 하는 일을 볼 수 있습니다. 광고 차단기, 디버깅 도구, 직장에서 추가하기도 합니다. 모르는 것이면 삭제하세요.';

  @override
  String get fingerprintRootOtherTip =>
      '대부분 직장이나 학교 Wi-Fi에 연결할 때 남은 것입니다. 이 컴퓨터에 설치된 모든 프로그램이 이름을 읽고 어디에 다녀왔는지 짐작할 수 있습니다.';

  @override
  String get fingerprintRootRemoval =>
      '이 컴퓨터에서 삭제할까요? 필요한 네트워크나 프로그램은 다시 신뢰를 요청하거나 작동하지 않습니다.';

  @override
  String get fingerprintRootAlert => '페이지 내용이 노출될 수 있습니다';

  @override
  String get fingerprintRootAdBlocker => '광고 차단기';

  @override
  String get fingerprintRootDeveloper => '디버깅 또는 개발 도구';

  @override
  String get fingerprintRootAntivirus => '백신 프로그램';

  @override
  String get fingerprintRootWorkplace => '직장 네트워크 관리';

  @override
  String fingerprintRootUntil(Object date) {
    return '$date까지';
  }

  @override
  String fingerprintRootForeignTip(String country, String expected) {
    return '$country에서 온 것이라 $expected 현지 사용자처럼 보이지 않습니다.';
  }

  @override
  String fingerprintRootLocalTip(Object country) {
    return '$country에서 온 것이라 현지 사용자처럼 보입니다.';
  }

  @override
  String get fingerprintRootUnplacedTip => '어느 나라의 것인지 알 수 없습니다.';

  @override
  String get realLatency => '실제 지연 시간';

  @override
  String get realLatencyHelp =>
      '서버 두 대를 거치면 웹사이트가 재는 TCP 지연 시간은 마지막 서버의 것이어서 몇 밀리초뿐인데 TLS 지연 시간은 내 것이라, 둘을 비교하면 프록시임이 드러납니다. 켜면 둘이 일치합니다.';

  @override
  String get realLatencyPrice =>
      '대신 새로 연결할 때마다 왕복이 한 번 늘어나고 업로드도 처음에는 조금 느려지며, 웹사이트에 직접 연결할 때와 같습니다.';

  @override
  String get realLatencyOn => 'TCP와 TLS 지연 시간이 일치합니다';

  @override
  String get realLatencyOff => '꺼짐: TCP와 TLS 지연 시간이 다릅니다';

  @override
  String get realLatencyHalf => '둘 중 한쪽에만 켜져 있습니다';

  @override
  String get realLatencyPartly => '일부 서버에만 켜져 있습니다';

  @override
  String get realLatencyTrouble => '켜져 있지만 완전히 작동하지는 않습니다';

  @override
  String get realLatencyOutdated => '먼저 서버를 업그레이드해야 합니다';

  @override
  String realLatencyUnpaired(Object servers) {
    return '먼저 추가할 서버: $servers';
  }

  @override
  String realLatencyChanging(Object server) {
    return '$server 변경 중…';
  }

  @override
  String realLatencyMessage(Object servers) {
    return '서버를 하나씩 차례로 변경합니다: $servers. 서버마다 연결이 몇 초간 끊깁니다.';
  }

  @override
  String realLatencyUnread(Object servers) {
    return '응답 없음: $servers';
  }

  @override
  String get realLatencyFailed => '일부는 변경하지 못했습니다';

  @override
  String get aiTalks => '진행 중인 대화';

  @override
  String aiTalkCount(int count) {
    return '$count개';
  }

  @override
  String get aiLevelCalm => '정상';

  @override
  String get aiLevelBusy => '조금 많음';

  @override
  String get aiLevelDanger => '위험';

  @override
  String aiSubtasks(int count) {
    return '하위 작업 $count';
  }

  @override
  String aiTalkRange(int from, int to) {
    return '$from–$to개';
  }

  @override
  String aiTalksFrom(int count) {
    return '$count개 이상';
  }

  @override
  String get aiLimits => '숫자 조정';

  @override
  String aiLimitUpTo(Object level) {
    return '$level 최대';
  }

  @override
  String get aiAwayWork => '자리를 비운 동안에도 실행';

  @override
  String aiHours(int count) {
    return '$count시간';
  }

  @override
  String get aiManyAccounts => '한 회사에 여러 계정';

  @override
  String aiAccountCount(int count) {
    return '$count개';
  }

  @override
  String get aiBehind => '백그라운드 요청';

  @override
  String get aiBehindWindow => '최근 10분';

  @override
  String get aiBehindNone => '연결한 다른 앱이 없음';

  @override
  String aiCallCount(int count) {
    return '약 $count회';
  }

  @override
  String get aiCallRelay => '위험: 로그인을 넘겨 씀';

  @override
  String get aiCallQuota => '로그인으로 남은 한도 확인';

  @override
  String get aiCallCoding => '코딩 앱의 요청';

  @override
  String get aiCallScript => '프로그램이 직접 보낸 요청';

  @override
  String get aiCallOther => '다른 앱의 요청';

  @override
  String get usageDay => '일';

  @override
  String get usageWeek => '주';

  @override
  String get usageMonth => '월';

  @override
  String get usageYear => '년';

  @override
  String get usageSoftware => '앱';

  @override
  String get usageServers => '서버';

  @override
  String get usageSites => '사이트';

  @override
  String get usageTotal => '총 사용량';

  @override
  String get usageIntroTitle => '트래픽을 어디에 썼는지 보기';

  @override
  String get usageIntro =>
      '켜 두면 앱, 서버, 사이트마다 사용한 트래픽을 기록합니다. 기록은 이 컴퓨터에만 저장되고 전송되지 않으며 언제든지 지울 수 있습니다.';

  @override
  String get usageStart => '기록 시작';

  @override
  String get usageStop => '기록 중지';

  @override
  String get usagePaused => '지금은 기록하지 않습니다. 아래는 이전에 기록한 내용입니다.';

  @override
  String get usageEmpty => '이 기간에는 트래픽이 없습니다';

  @override
  String get usageWaiting => '기록 중입니다. 잠시 후 다시 확인하세요.';

  @override
  String usageAll(Object count) {
    return '전체 $count개';
  }

  @override
  String usageTop(Object count) {
    return '상위 $count개';
  }

  @override
  String get usageSeeRequests => '연결 기록 보기';

  @override
  String get usageClear => '기록 지우기';

  @override
  String get usageClearTip => '이 컴퓨터에 기록된 트래픽이 모두 삭제되며 되돌릴 수 없습니다.';

  @override
  String get usagePrevious => '이전';

  @override
  String get usageNext => '다음';

  @override
  String get requestsAllSoftware => '모든 앱';

  @override
  String get requestsAllServers => '모든 서버';

  @override
  String get requestsEmpty => '사이트나 앱을 열면 요청이 여기에 표시됩니다.';

  @override
  String get requestsOngoing => '진행 중';

  @override
  String get trafficAmount => '사용량';

  @override
  String get trafficLog => '연결 기록';

  @override
  String get serversInUse => '접속에 사용';

  @override
  String get serversManaged => '내가 관리';

  @override
  String get addServerFirst => '첫 서버를 추가하세요';

  @override
  String get addServerHaveLink => '링크가 있어요';

  @override
  String get addServerHaveLinkHint => '제공업체나 친구에게 받은 링크를 붙여 넣기만 하면 됩니다';

  @override
  String get addServerOwn => '직접 만들기';

  @override
  String get addServerOwnHint => '먼저 클라우드 서버를 빌려야 합니다';

  @override
  String get addServerPaste => '링크 붙여 넣기';

  @override
  String get addServerPasteHint => '구독 링크 또는 공유 링크';

  @override
  String get addServerScan => 'QR 코드 스캔';

  @override
  String get addServerScanHint => '받은 코드에 카메라를 맞추세요';

  @override
  String get addServerScanImage => 'QR 코드 이미지 선택';

  @override
  String get addServerMore => '다른 방법';

  @override
  String get addServerFile => '파일 선택';

  @override
  String get addServerManual => '직접 입력';

  @override
  String get addServerPanel => '기존 Mintyx 패널 연결';

  @override
  String get fingerprintGroupSoftware => '소프트웨어';

  @override
  String get fingerprintSoftware => '위험한 소프트웨어';

  @override
  String get fingerprintSoftwareRunning => '실행 중';

  @override
  String get fingerprintSoftwarePhone => 'iPhone용';

  @override
  String get fingerprintSoftwareUninstall => '제거하러 가기';

  @override
  String get fingerprintSoftwareScopeTip =>
      '웹사이트는 설치된 프로그램을 거의 읽지 못하지만 이 컴퓨터의 앱은 읽을 수 있습니다. 이 목록은 경험에 따른 것이며, 목록에 있다고 계정이 반드시 정지되는 것은 아닙니다.';

  @override
  String get fingerprintSoftwareEmulator => 'Android 에뮬레이터';

  @override
  String get fingerprintSoftwareEmulatorTip =>
      'Android 에뮬레이터는 대량 가입에 자주 쓰여, 이를 발견하면 더 엄격히 검사하거나 로그인을 막는 앱이 많습니다.';

  @override
  String get fingerprintSoftwareMultiAccount => '지문 브라우저';

  @override
  String get fingerprintSoftwareMultiAccountTip =>
      '컴퓨터 한 대를 여러 대처럼 보이게 해 많은 계정을 돌리는 도구입니다. 이를 본 앱은 내 계정도 대량 운영으로 여길 수 있습니다.';

  @override
  String get fingerprintSoftwareCloneTool => '다중 실행 도구';

  @override
  String get fingerprintSoftwareCloneToolTip =>
      '같은 프로그램을 서로 분리해 여러 개 실행하므로 대량 계정 운영의 신호로 여겨지기 쉽습니다.';

  @override
  String get fingerprintSoftwareMacro => '자동 클릭';

  @override
  String get fingerprintSoftwareMacroTip =>
      '사람 대신 클릭하고 입력하므로 내 조작도 자동으로 한 것으로 여겨질 수 있습니다.';

  @override
  String get fingerprintSoftwareCheat => '치트 도구';

  @override
  String get fingerprintSoftwareCheatTip =>
      '다른 프로그램의 메모리나 속도를 바꿉니다. 게임과 결제 앱은 이것이 있으면 실행을 거부할 수 있습니다.';

  @override
  String get fingerprintSoftwareRemoteControl => '원격 제어';

  @override
  String get fingerprintSoftwareRemoteControlTip =>
      '실행 중에는 다른 사람이 이 컴퓨터를 보거나 조작할 수 있고, 은행·결제 앱이 거래를 막을 수 있습니다. 쓰지 않을 때는 종료하세요.';

  @override
  String get fingerprintSoftwareRemoteControlIdleTip =>
      '설치되어 있지만 지금은 실행 중이 아닙니다. 실행 중에는 은행·결제 앱이 거래를 막을 수 있습니다.';

  @override
  String get fingerprintSoftwarePhoneTip => 'iPhone용입니다. 컴퓨터용은 발견되지 않았습니다.';

  @override
  String get fingerprintSoftwareVirtualMachine => '가상 머신';

  @override
  String get fingerprintSoftwareVirtualMachineTip =>
      '한 컴퓨터에서 여러 시스템을 돌릴 수 있고, 추가된 가상 네트워크 어댑터를 앱이 볼 수 있습니다.';

  @override
  String get fingerprintSoftwareProxy => '다른 프록시 앱';

  @override
  String get fingerprintSoftwareProxyTip =>
      'Myntra와 시스템 프록시를 두고 다툴 수 있고, 추가된 가상 어댑터를 앱이 볼 수 있습니다. 쓰지 않으면 종료하거나 제거하세요.';

  @override
  String get fingerprintSoftwarePrivateNetwork => '사설 네트워크';

  @override
  String get fingerprintSoftwarePrivateNetworkTip =>
      '앱이 볼 수 있는 가상 네트워크 어댑터를 추가하며 트래픽 경로를 바꿀 수 있습니다.';

  @override
  String get fingerprintSoftwareGameBooster => '게임 가속기';

  @override
  String get fingerprintSoftwareGameBoosterTip =>
      '가상 어댑터나 드라이버를 추가할 수 있고, 일부 트래픽이 Myntra를 거치지 않을 수 있습니다.';

  @override
  String get fingerprintSoftwareWorkplaceAccess => '직장·학교 접속';

  @override
  String get fingerprintSoftwareWorkplaceAccessTip =>
      '직장이나 학교 내부망에 연결하며, 이 컴퓨터를 검사하거나 일부 트래픽을 맡을 수 있습니다.';

  @override
  String get fingerprintSoftwarePacketCapture => '패킷 캡처';

  @override
  String get fingerprintSoftwarePacketCaptureTip =>
      '네트워크로 오가는 내용을 읽으며 루트 인증서를 함께 설치하는 경우가 많습니다. 이것이 있으면 연결을 거부하는 앱도 있습니다.';

  @override
  String get fingerprintSoftwareDevTool => '개발 도구';

  @override
  String get fingerprintSoftwareDevToolTip =>
      '개발자용 도구입니다. 목록에만 표시하고 위험으로 세지 않습니다.';

  @override
  String get fingerprintScreenSharing => '화면 공유';

  @override
  String get fingerprintGroupNetwork => '네트워크 및 프록시';

  @override
  String get fingerprintGroupSecurity => '시스템 및 보안';

  @override
  String get fingerprintHostsFile => 'Hosts 파일';

  @override
  String get fingerprintListeningPorts => '수신 대기 포트';

  @override
  String get fingerprintProxyEnv => '프록시 환경 변수';

  @override
  String get fingerprintAdapterDns => '어댑터 및 DNS';

  @override
  String get fingerprintNtp => '시간 동기화';

  @override
  String get fingerprintRemoteAccess => '원격 액세스';

  @override
  String get fingerprintWindowsSecurity => 'Windows 보안';

  @override
  String get fingerprintWindowsLicense => 'Windows 정품 인증';

  @override
  String get fingerprintWindowsDevInsider => '개발자 및 Insider';

  @override
  String get fingerprintSecuritySoftware => '보안 소프트웨어';

  @override
  String get fingerprintAccountSession => '계정 및 UAC';

  @override
  String get fingerprintHardwareProfile => '하드웨어 및 TPM';

  @override
  String get fingerprintClean => '정상';

  @override
  String get fingerprintLocalPortOpen => '로컬 포트 열림';

  @override
  String fingerprintClockSkew(int seconds) {
    return '$seconds초 오차';
  }

  @override
  String get fingerprintNtpOff => '동기화 안 됨';

  @override
  String get fingerprintRemoteSession => '원격 세션';

  @override
  String get fingerprintTestSigning => '테스트 서명 켜짐';

  @override
  String get fingerprintKernelDebug => '커널 디버그 켜짐';

  @override
  String get fingerprintCodeIntegrityOff => '코드 무결성 꺼짐';

  @override
  String get fingerprintSecureBootOff => '보안 부팅 꺼짐';

  @override
  String get fingerprintDefenderOff => 'Defender 중지됨';

  @override
  String get fingerprintDefenderRtpOff => '실시간 보호 꺼짐';

  @override
  String get fingerprintDefenderTamperOff => '변조 보호 꺼짐';

  @override
  String fingerprintDefenderSigStale(int days) {
    return '정의 파일 $days일 경과';
  }

  @override
  String get fingerprintKmsDetected => 'KMS 구성됨';

  @override
  String get fingerprintWindowsUnactivated => '인증되지 않음';

  @override
  String get fingerprintDevMode => '개발자 모드';

  @override
  String get fingerprintInsider => 'Insider Preview';

  @override
  String get fingerprintBuiltinAdmin => '기본 제공 관리자';

  @override
  String get fingerprintUacDisabled => 'UAC 꺼짐';

  @override
  String get fingerprintVmDetected => '가상 머신 감지됨';

  @override
  String get fingerprintTpmMissing => 'TPM 2.0 없음';

  @override
  String get fingerprintVirtualDisplay => '가상 디스플레이';

  @override
  String fingerprintUptimeHours(int hours) {
    return '가동 $hours시간';
  }

  @override
  String get fingerprintPowerBattery => '배터리 있음';

  @override
  String get fingerprintPowerAc => '전원 전용';

  @override
  String get fingerprintOpenFolder => '폴더 열기';

  @override
  String get fingerprintListeningPortsCloseOwn => '로컬 포트 닫기';

  @override
  String get fingerprintProxyEnvClear => '사용자 프록시 변수 제거';

  @override
  String get fingerprintHostsTip =>
      '시스템 hosts 파일이 모니터링 대상 도메인을 리디렉션하고 있습니다. 폴더를 열어 불필요한 항목을 제거하세요.';

  @override
  String get fingerprintListeningPortsTip =>
      '수신 대기 중인 프록시, 디버깅 또는 원격 액세스 포트는 이 컴퓨터의 모든 프로그램에 보입니다. 터널이 트래픽을 처리할 때는 불필요한 포트를 닫으세요.';

  @override
  String get fingerprintProxyEnvTip =>
      '환경 변수가 로컬 도구의 프록시, TLS 또는 AI API 설정을 덮어쓰고 있습니다. 사용하지 않는 사용자 프록시 변수를 제거하거나 시스템 환경 변수를 확인하세요.';

  @override
  String get fingerprintAdapterDnsTip =>
      '물리적 네트워크 어댑터가 중국 본토 DNS 서버를 사용하거나 추가 가상 VPN/프록시 어댑터가 함께 활성화되어 있습니다.';

  @override
  String get fingerprintNtpChinaTip =>
      'Windows 시간 동기화가 중국 본토 NTP 서버를 가리키고 있습니다. 날짜 및 시간 설정에서 time.windows.com 같은 글로벌 서버로 변경하세요.';

  @override
  String get fingerprintNtpOffTip =>
      '시스템 시간 동기화가 꺼져 있거나 시계가 네트워크 시간과 30초 이상 차이 납니다. 날짜 및 시간 설정에서 동기화하세요.';

  @override
  String get fingerprintRemoteSessionTip =>
      '높은 위험: 지금 원격 데스크톱 등 원격 연결로 이 컴퓨터를 사용하고 있습니다. 컴퓨터의 프로그램이 이를 볼 수 있습니다.';

  @override
  String get fingerprintRemoteAccessTip =>
      '이 컴퓨터에 원격 데스크톱, 화면 공유, OpenSSH 중 하나가 켜져 있거나 기업 도메인에 가입되어 있습니다.';

  @override
  String get fingerprintWindowsSecurityTip =>
      '핵심 Windows 보안 보호 기능이 약화되었거나 꺼져 있습니다. 보안 부팅, Windows 보안 및 코드 무결성 설정을 확인하세요.';

  @override
  String get fingerprintWindowsLicenseTip =>
      'Windows가 KMS 인증 서버를 사용하거나 정품 인증되지 않았습니다. 시스템 설정의 정품 인증을 확인하세요.';

  @override
  String get fingerprintWindowsDevInsiderTip =>
      '개발자 모드 또는 Windows Insider Preview가 켜져 있습니다. 비표준 릴리스 채널은 일반 PC와 구별됩니다.';

  @override
  String get fingerprintSecuritySoftwareTip =>
      '전역 DLL 후크 또는 타사 보안 제품이 감지되었습니다. DLL 후크와 보안 프로그램은 앱 프로세스를 변경해 눈에 띕니다.';

  @override
  String get fingerprintAccountSessionTip =>
      '기본 제공 Administrator 계정 일상 사용, UAC 비활성화 또는 CJK 사용자 이름은 로컬 환경 검사에서 눈에 띕니다.';

  @override
  String get fingerprintHardwareProfileTip =>
      '가상 머신 지표, TPM 2.0 부재 또는 가상/헤드리스 디스플레이가 감지되었습니다. 가상화 환경은 더 엄격하게 검사됩니다.';

  @override
  String get aiLockedWork => '화면이 잠긴 동안 계속 실행됨';

  @override
  String get aiRemoteSessionWork => '원격 세션에서 실행 중';

  @override
  String aiMinutes(int count) {
    return '$count분';
  }
}
