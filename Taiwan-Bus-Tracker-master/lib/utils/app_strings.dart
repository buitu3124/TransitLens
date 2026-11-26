// App-wide translation strings — Traditional Chinese / English toggle.
// Flat key → {zh, en} lookup, plus small template helpers for compound
// strings (mins remaining, walk hints, etc.) that can't be a static map entry.

enum AppLanguage { zh, en }

class AppStrings {
  AppStrings._();

  static const Map<String, Map<AppLanguage, String>> _strings = {
    // ── Shared ──────────────────────────────────────────────────────────
    'outbound': {AppLanguage.en: 'Outbound', AppLanguage.zh: '去程'},
    'inbound': {AppLanguage.en: 'Inbound', AppLanguage.zh: '回程'},
    'route': {AppLanguage.en: 'Route', AppLanguage.zh: '路線'},
    'searching': {AppLanguage.en: 'Searching…', AppLanguage.zh: '搜尋中…'},
    'retry': {AppLanguage.en: 'Retry', AppLanguage.zh: '重試'},
    'drive': {AppLanguage.en: 'Drive', AppLanguage.zh: '開車'},
    'walk': {AppLanguage.en: 'Walk', AppLanguage.zh: '步行'},
    'updatesEvery30s': {
      AppLanguage.en: 'Updates every 30s',
      AppLanguage.zh: '每 30 秒更新'
    },
    'arrivingSoonHeader': {
      AppLanguage.en: 'Arriving soon',
      AppLanguage.zh: '即將抵達'
    },
    'noBusesArrivingSoon': {
      AppLanguage.en: 'No buses arriving soon',
      AppLanguage.zh: '近期無公車抵達'
    },
    'resultsHeader': {AppLanguage.en: 'RESULTS', AppLanguage.zh: '搜尋結果'},
    'searchRoutesTitle': {
      AppLanguage.en: 'Search Routes',
      AppLanguage.zh: '搜尋路線'
    },
    'tooManyRequestsRetry': {
      AppLanguage.en: 'Too many requests\nWait a moment and retry',
      AppLanguage.zh: '請求過多\n請稍後再試'
    },

    // ── Map screen ──────────────────────────────────────────────────────
    'searchLocationHint': {
      AppLanguage.en: 'Search for a place',
      AppLanguage.zh: '搜尋地點'
    },
    'findingRoutes': {
      AppLanguage.en: 'Finding routes…',
      AppLanguage.zh: '正在尋找路線…'
    },
    'noRoutesFound': {
      AppLanguage.en: 'No routes found',
      AppLanguage.zh: '找不到路線'
    },
    'getDirectionsToStop': {
      AppLanguage.en: 'Get directions to this stop',
      AppLanguage.zh: '前往此站的路線指引'
    },
    'stopLocationUnavailable': {
      AppLanguage.en: 'Stop location data unavailable',
      AppLanguage.zh: '站牌位置資料無法取得'
    },
    'nearbyTab': {AppLanguage.en: 'Nearby', AppLanguage.zh: '附近'},
    'routesTab': {AppLanguage.en: 'Routes', AppLanguage.zh: '路線'},
    'gettingLocation': {
      AppLanguage.en: 'Getting location…',
      AppLanguage.zh: '正在取得位置…'
    },
    'noNearbyStops': {
      AppLanguage.en: 'No nearby bus stops',
      AppLanguage.zh: '附近沒有公車站'
    },
    'busServiceInactiveShort': {
      AppLanguage.en: 'Bus service inactive (06:00–23:00)',
      AppLanguage.zh: '公車服務未營運（06:00–23:00）'
    },
    'approach': {AppLanguage.en: 'Approach', AppLanguage.zh: '即將進站'},
    'servOver': {AppLanguage.en: 'Serv Over', AppLanguage.zh: '今日停駛'},
    'arriving': {AppLanguage.en: 'Arriving', AppLanguage.zh: '即將抵達'},
    'enterRouteNumberHint': {
      AppLanguage.en: 'Enter route number (e.g. 52)',
      AppLanguage.zh: '輸入路線號碼（例如 52）'
    },
    'searchFailedTryAgain': {
      AppLanguage.en: 'Search failed, try again',
      AppLanguage.zh: '搜尋失敗，請再試一次'
    },
    'routeNotFound': {
      AppLanguage.en: 'Route not found',
      AppLanguage.zh: '找不到路線'
    },
    'searchTaichungRoutes': {
      AppLanguage.en: 'Search Taichung bus routes',
      AppLanguage.zh: '搜尋台中公車路線'
    },
    'noLocationsFound': {
      AppLanguage.en: 'No locations found',
      AppLanguage.zh: '找不到地點'
    },
    'voiceListening': {
      AppLanguage.en: 'Listening…',
      AppLanguage.zh: '聆聽中…'
    },
    'voiceHoldMicToTalk': {
      AppLanguage.en: 'Hold the mic and speak',
      AppLanguage.zh: '按住麥克風說話'
    },
    'voiceShowingNearby': {
      AppLanguage.en: 'Showing nearby stops',
      AppLanguage.zh: '正在顯示附近站牌'
    },
    'voiceNotUnderstood': {
      AppLanguage.en: "Sorry, I didn't catch that. Try a route number or place name.",
      AppLanguage.zh: '抱歉，我沒有聽懂，請試著說出路線號碼或地點名稱。'
    },
    'voiceUnavailable': {
      AppLanguage.en: 'Voice input unavailable on this device',
      AppLanguage.zh: '此裝置無法使用語音輸入'
    },

    // ── Search screen ───────────────────────────────────────────────────
    'enterRouteNumberEllipsis': {
      AppLanguage.en: 'Enter route number, e.g. 52…',
      AppLanguage.zh: '輸入路線號碼，例如 52…'
    },
    'tooManyRequestsWait': {
      AppLanguage.en: 'Too many requests — wait a moment and try again',
      AppLanguage.zh: '請求過多，請稍後再試'
    },
    'searchUnavailable': {
      AppLanguage.en: 'Search unavailable',
      AppLanguage.zh: '搜尋服務無法使用'
    },
    'popularRoutesHeader': {
      AppLanguage.en: 'POPULAR ROUTES',
      AppLanguage.zh: '熱門路線'
    },
    'enterBusRouteNumberHint': {
      AppLanguage.en: 'Enter a bus route number, e.g. "52" or "301"',
      AppLanguage.zh: '輸入公車路線號碼，例如「52」或「301」'
    },
    'tryRouteNumberLike': {
      AppLanguage.en: 'Try a route number like "52" or "301"',
      AppLanguage.zh: '請嘗試輸入路線號碼，例如「52」或「301」'
    },

    // ── Route detail screen ─────────────────────────────────────────────
    'serviceInactiveLong': {
      AppLanguage.en:
          'Bus service is inactive right now (operating hours: 06:00–23:00). Stop list is still available.',
      AppLanguage.zh: '公車服務目前未營運（營運時間 06:00–23:00）。站牌列表仍可查看。'
    },
    'couldNotLoadStops': {
      AppLanguage.en: 'Could not load stops',
      AppLanguage.zh: '無法載入站牌資料'
    },
    'noStopData': {AppLanguage.en: 'No stop data', AppLanguage.zh: '無站牌資料'},

    // ── Stop detail screen ──────────────────────────────────────────────
    'loadingEllipsis': {AppLanguage.en: 'Loading…', AppLanguage.zh: '載入中…'},
    'couldNotLoadArrivals': {
      AppLanguage.en: 'Could not load arrivals',
      AppLanguage.zh: '無法載入到站資料'
    },

    // ── Favourites screen ───────────────────────────────────────────────
    'savedRoutesTitle': {
      AppLanguage.en: 'Saved Routes',
      AppLanguage.zh: '收藏路線'
    },
    'noSavedRoutesYet': {
      AppLanguage.en: 'No saved routes yet',
      AppLanguage.zh: '尚無收藏路線'
    },
    'starRouteHint': {
      AppLanguage.en: 'Star a route on its detail page to save it here',
      AppLanguage.zh: '在路線詳情頁點擊星號即可收藏至此'
    },

    // ── Scan screen ─────────────────────────────────────────────────────
    'scanBusStopTitle': {
      AppLanguage.en: 'Scan Bus Stop',
      AppLanguage.zh: '掃描公車站牌'
    },

    // ── Sign language screen ────────────────────────────────────────────
    'signTitle': {AppLanguage.en: 'Sign Language', AppLanguage.zh: '手語溝通'},
    'signModeSign': {AppLanguage.en: 'Sign', AppLanguage.zh: '手語'},
    'signModeVoice': {AppLanguage.en: 'Voice', AppLanguage.zh: '語音'},
    'signModeRoute': {AppLanguage.en: 'Directions', AppLanguage.zh: '路線'},
    'signRouteHint': {
      AppLanguage.en: 'Where do you want to go?',
      AppLanguage.zh: '你想去哪裡？'
    },
    'signRouteHelp': {
      AppLanguage.en: 'Type or say a place (e.g. "Fengjia Night Market") — the signer shows the way: walk to the stop, which bus, where to get off.',
      AppLanguage.zh: '輸入或說出地點（例如「逢甲夜市」）— 手語人物會比出怎麼走：走到哪個站、搭哪班公車、在哪裡下車。'
    },
    'signRoutePlanning': {AppLanguage.en: 'Finding the way to', AppLanguage.zh: '正在規劃路線：'},
    'signRouteNone': {
      AppLanguage.en: 'No bus route found to that place. Try another name.',
      AppLanguage.zh: '找不到前往該地點的公車路線，請換個名稱試試。'
    },
    'signRouteError': {
      AppLanguage.en: 'Could not plan the route. Check the internet connection.',
      AppLanguage.zh: '無法規劃路線，請檢查網路連線。'
    },
    'signRouteSignAll': {AppLanguage.en: 'Sign all', AppLanguage.zh: '全部比'},
    'signRouteSearchFor': {AppLanguage.en: 'Find the way to', AppLanguage.zh: '規劃路線到'},
    'signRouteSlow': {
      AppLanguage.en: 'Route search took too long. Check the internet connection and try again.',
      AppLanguage.zh: '路線搜尋逾時，請檢查網路後再試一次。'
    },
    'signRouteApprox': {
      AppLanguage.en: 'Location unavailable — starting from Taichung Station.',
      AppLanguage.zh: '無法取得位置 — 以台中車站為起點。'
    },
    'signInputHint': {
      AppLanguage.en: 'Type anything — slang OK, e.g. "wen bus 52 plz"',
      AppLanguage.zh: '輸入任何字，可用火星文，例如「3Q 偶要下車」'
    },
    'signListening': {AppLanguage.en: 'Listening…', AppLanguage.zh: '聆聽中…'},
    'signTranslating': {
      AppLanguage.en: 'Translating to sign language…',
      AppLanguage.zh: '正在翻譯成手語…'
    },
    'signOfflineUsed': {
      AppLanguage.en: 'used offline translation',
      AppLanguage.zh: '改用離線翻譯'
    },
    'signDidYouMean': {AppLanguage.en: 'SAY IT AS', AppLanguage.zh: '建議句子'},
    'signWordByWord': {AppLanguage.en: 'Word by word', AppLanguage.zh: '逐字打手語'},
    'signEmpty': {
      AppLanguage.en: 'Type or tap a phrase and the avatar will sign it',
      AppLanguage.zh: '輸入或點選句子，虛擬人物會用手語比出來'
    },
    'signHelpSign': {
      AppLanguage.en:
          'Type or speak to a Deaf person — the avatar signs your phrase.\nDrag the avatar to rotate it.',
      AppLanguage.zh: '輸入或說話給聽障朋友 — 虛擬人物會用手語比給對方看。\n拖曳可旋轉人物。'
    },
    'signHelpVoice': {
      AppLanguage.en:
          'For Deaf riders: type or tap a phrase and the phone will say it out loud.',
      AppLanguage.zh: '給聽障乘客：輸入或點選句子，手機會幫你唸出來。'
    },
    'signReplay': {AppLanguage.en: 'Replay', AppLanguage.zh: '重播'},
    'signSpeed': {AppLanguage.en: 'Slow / normal speed', AppLanguage.zh: '慢速 / 正常速度'},
    'signSpeak': {AppLanguage.en: 'Speak', AppLanguage.zh: '語音輸入'},
    'signSend': {AppLanguage.en: 'Send', AppLanguage.zh: '送出'},
    'signGotIt': {AppLanguage.en: 'Got it', AppLanguage.zh: '知道了'},
    'signAboutTitle': {AppLanguage.en: 'About the signs', AppLanguage.zh: '關於手語'},
    'signAboutBody': {
      AppLanguage.en:
          'The avatar\'s signs are simplified approximations and have not been checked by a Taiwan Sign Language signer. '
              'Words without a sign are shown as text with a "write" gesture. Numbers are signed digit by digit. '
              'Always keep the caption visible so the meaning gets across.',
      AppLanguage.zh: '虛擬人物的手語為簡化示意，尚未經台灣手語使用者審核。'
          '沒有對應手語的詞會以「書寫」手勢加上文字顯示，數字則逐位比出。'
          '請保持字幕可見，確保意思正確傳達。'
    },
    'camera': {AppLanguage.en: 'Camera', AppLanguage.zh: '相機'},
    'gallery': {AppLanguage.en: 'Gallery', AppLanguage.zh: '相簿'},
    'readingSign': {
      AppLanguage.en: 'Reading sign…',
      AppLanguage.zh: '正在辨識站牌…'
    },
    'noRouteNumbersFound': {
      AppLanguage.en:
          'No bus route numbers found in this image.\nMake sure the sign is clear and well-lit.',
      AppLanguage.zh: '在這張圖片中找不到公車路線號碼。\n請確認站牌清晰且光線充足。'
    },
    'couldNotProcessImage': {
      AppLanguage.en: 'Could not process image. Please try again.',
      AppLanguage.zh: '無法處理圖片，請再試一次。'
    },
    'cameraPermissionDenied': {
      AppLanguage.en: 'Camera access is off. Allow it in Settings, or pick a photo from the gallery.',
      AppLanguage.zh: '相機權限未開啟，請至設定允許，或從相簿選擇照片。'
    },
    'cameraUnavailable': {
      AppLanguage.en: 'Camera could not start. Try picking a photo from the gallery.',
      AppLanguage.zh: '無法啟動相機，請改從相簿選擇照片。'
    },
    'notFoundInTaichung': {
      AppLanguage.en: 'NOT FOUND IN TAICHUNG',
      AppLanguage.zh: '台中未找到符合路線'
    },
    'pointCameraAtSign': {
      AppLanguage.en: 'Point your camera at a bus stop sign',
      AppLanguage.zh: '將相機對準公車站牌'
    },
    'appWillReadRouteNumbers': {
      AppLanguage.en:
          "The app will read the route numbers and show each bus's schedule",
      AppLanguage.zh: '應用程式會辨識路線號碼並顯示各班公車的時刻資訊'
    },
    'tapForStopsEtas': {
      AppLanguage.en: 'Tap for stops & ETAs ›',
      AppLanguage.zh: '點擊查看站牌與到站時間 ›'
    },

    // ── Bottom nav ──────────────────────────────────────────────────────
    'mapTab': {AppLanguage.en: 'Map', AppLanguage.zh: '地圖'},
    'savedTab': {AppLanguage.en: 'Saved', AppLanguage.zh: '收藏'},

    // ── AI hub & chat ───────────────────────────────────────────────────
    'aiHubTitle': {AppLanguage.en: 'AI', AppLanguage.zh: 'AI 助理'},
    'aiHubSub': {
      AppLanguage.en: 'Choose what you want to do',
      AppLanguage.zh: '選擇你要使用的功能'
    },
    'aiChatTitle': {AppLanguage.en: 'AI Chat Assistant', AppLanguage.zh: 'AI 聊天助理'},
    'aiChatDesc': {
      AppLanguage.en: 'Ask anything — slang and typos are fine. Answers can be read aloud or signed.',
      AppLanguage.zh: '想問什麼都可以，火星文、錯字也看得懂。回答可以唸出來或用手語比出來。'
    },
    'signDesc': {
      AppLanguage.en: 'Type or speak a word or phrase and the 3D signer translates it into sign language.',
      AppLanguage.zh: '輸入或說出詞語、句子，3D 人物會翻譯成手語比給你看。'
    },
    'aiStatusOn': {
      AppLanguage.en: 'AI connected.',
      AppLanguage.zh: 'AI 已連線。'
    },
    'aiStatusOff': {
      AppLanguage.en: 'AI is not set up — chat is unavailable; sign language works offline.',
      AppLanguage.zh: '尚未設定 AI — 無法聊天；手語可離線使用。'
    },
    'aiNotSetUp': {
      AppLanguage.en: 'AI is not set up. Run the app with sign_ai.local.json (API key) to chat.',
      AppLanguage.zh: '尚未設定 AI。請以 sign_ai.local.json（API 金鑰）啟動 App 才能聊天。'
    },
    'aiChatWelcome': {AppLanguage.en: 'Hi! How can I help?', AppLanguage.zh: '嗨！需要什麼幫忙？'},
    'aiChatWelcomeSub': {
      AppLanguage.en: 'Write any way you like — teencode, slang or any language.',
      AppLanguage.zh: '怎麼打都可以 — 火星文、縮寫或任何語言。'
    },
    'aiChatHint': {AppLanguage.en: 'Message the AI…', AppLanguage.zh: '傳訊息給 AI…'},
    'aiNewChat': {AppLanguage.en: 'New chat', AppLanguage.zh: '新對話'},
    'aiReadAloud': {AppLanguage.en: 'Read aloud', AppLanguage.zh: '朗讀'},
    'aiSignThis': {AppLanguage.en: 'Sign this', AppLanguage.zh: '用手語比'},

    // ── Route options (fastest / shortest) ─────────────────────────────
    'fastestRoute': {AppLanguage.en: 'Fastest', AppLanguage.zh: '最快'},
    'shortestRoute': {AppLanguage.en: 'Shortest', AppLanguage.zh: '最短'},
    'easiestRoute': {AppLanguage.en: 'Easiest', AppLanguage.zh: '最方便'},
    'bestAllRound': {
      AppLanguage.en: 'Fastest, easiest & shortest route',
      AppLanguage.zh: '此路線最快、最方便也最短'
    },
    'viewRoutes': {AppLanguage.en: 'Routes', AppLanguage.zh: '查看路線'},
    'switchLanguage': {
      AppLanguage.en: 'Switch to Chinese',
      AppLanguage.zh: '切換為英文'
    },
    'myLocation': {AppLanguage.en: 'My location', AppLanguage.zh: '我的位置'},
    'tapForRecommended': {
      AppLanguage.en: 'Tap to see recommended routes',
      AppLanguage.zh: '點此查看推薦路線'
    },
    'restoredAfterCrash': {
      AppLanguage.en: 'Something went wrong — restored where you left off',
      AppLanguage.zh: '發生錯誤，已為您恢復先前的畫面'
    },

    // ── formatEta ───────────────────────────────────────────────────────
    'notDeparted': {AppLanguage.en: 'Not departed', AppLanguage.zh: '尚未發車'},
  };

  static String t(AppLanguage lang, String key) {
    return _strings[key]?[lang] ?? key;
  }

  // ── Template helpers (can't be a flat map entry) ──────────────────────

  static String route(AppLanguage lang, String routeName) {
    return lang == AppLanguage.zh ? '$routeName 路線' : 'Route $routeName';
  }

  static String stopFallbackLabel(AppLanguage lang, int sequence) {
    return lang == AppLanguage.zh ? '站牌 $sequence' : 'Stop $sequence';
  }

  static String toDestination(AppLanguage lang, String destination) {
    return lang == AppLanguage.zh ? '往 $destination' : 'To $destination';
  }

  static String minsLabel(AppLanguage lang, int mins) {
    if (lang == AppLanguage.zh) return '$mins 分';
    return mins == 1 ? '1 min' : '$mins min';
  }

  static String approxMinsLabel(AppLanguage lang, int mins) {
    return lang == AppLanguage.zh ? '約 $mins 分鐘' : '~$mins min';
  }

  static String walkHintLabel(
      AppLanguage lang, int mins, String distLabel, String destination) {
    return lang == AppLanguage.zh
        ? '步行 $mins 分鐘（$distLabel）至 $destination'
        : 'Walk ${mins}min ($distLabel) to $destination';
  }

  static String busesInService(AppLanguage lang, int count) {
    return lang == AppLanguage.zh ? '$count 輛公車行駛中' : '$count buses in service';
  }

  static String noRoutesFoundForQuery(AppLanguage lang, String query) {
    return lang == AppLanguage.zh
        ? '找不到符合「$query」的路線'
        : 'No routes found for "$query"';
  }

  static String detectedBusRoutes(AppLanguage lang, int count) {
    if (lang == AppLanguage.zh) return '偵測到 $count 條公車路線';
    return 'DETECTED $count BUS ROUTE${count == 1 ? '' : 'S'}';
  }

  static String numbersDetectedNoneMatched(AppLanguage lang, String numbers) {
    return lang == AppLanguage.zh
        ? '偵測到號碼（$numbers），但皆未符合台中公車路線。'
        : 'Numbers detected ($numbers) but none matched Taichung bus routes.';
  }

  static String voiceOpeningRoute(AppLanguage lang, String routeName) {
    return lang == AppLanguage.zh
        ? '正在開啟 $routeName 路線'
        : 'Opening route $routeName';
  }

  static String frequentTripLabel(AppLanguage lang, int days) {
    return lang == AppLanguage.zh ? '常用路線 · $days 天' : 'Usual trip · $days days';
  }

  static String usualTripBanner(AppLanguage lang, String destination) {
    return lang == AppLanguage.zh
        ? '常用路線：往 $destination'
        : 'Usual trip: to $destination';
  }

  // Number of bus changes on a route; 0 = no change needed.
  static String transfersLabel(AppLanguage lang, int transfers) {
    if (transfers == 0) return lang == AppLanguage.zh ? '直達' : 'Direct';
    return lang == AppLanguage.zh
        ? '轉乘 $transfers 次'
        : '$transfers transfer${transfers == 1 ? '' : 's'}';
  }

  static String walkLabel(AppLanguage lang, int meters) {
    final dist = meters < 1000
        ? (lang == AppLanguage.zh ? '$meters 公尺' : '$meters m')
        : (lang == AppLanguage.zh
            ? '${(meters / 1000).toStringAsFixed(1)} 公里'
            : '${(meters / 1000).toStringAsFixed(1)} km');
    return lang == AppLanguage.zh ? '步行 $dist' : '$dist walk';
  }

  static String nearbyStopsCount(AppLanguage lang, int count, int radius) {
    if (lang == AppLanguage.zh) return '附近 $radius 公尺內有 $count 個公車站';
    return '$count bus stop${count == 1 ? '' : 's'} within $radius m';
  }

  static String resultsCount(AppLanguage lang, int count) {
    return lang == AppLanguage.zh
        ? '搜尋結果 · $count 條路線'
        : 'Results · $count route${count == 1 ? '' : 's'}';
  }

  static String voiceFindingDirections(AppLanguage lang, String destination) {
    return lang == AppLanguage.zh
        ? '正在查詢往 $destination 的路線'
        : 'Finding directions to $destination';
  }
}
