// The app's words in English, Telugu and Hindi.
//
// Every string lives in the table below as [English, Telugu, Hindi]; `{0}`,
// `{1}` are filled in by the caller. The server writes its game log and error
// messages in English, so [localizeLog] and [localizeError] translate those by
// recognising their shape.

enum Lang {
  en('English', 'en-IN'),
  te('తెలుగు', 'te-IN'),
  hi('हिन्दी', 'hi-IN');

  /// The language's own name, as shown on the language buttons.
  final String label;

  /// The voice to ask for when speaking aloud.
  final String speechLocale;
  const Lang(this.label, this.speechLocale);

  static Lang fromCode(String? code) {
    final c = (code ?? '').toLowerCase();
    for (final l in values) {
      if (c == l.name || c.startsWith('${l.name}_') || c.startsWith('${l.name}-')) return l;
    }
    return en;
  }
}

Lang currentLang = Lang.en;

/// The string for [key] in the current language, with `{n}` replaced by [args].
String tr(String key, [List<Object?> args = const []]) {
  final row = _strings[key];
  assert(row != null, 'Missing string: $key');
  var text = row == null ? key : row[currentLang.index];
  for (var i = 0; i < args.length; i++) {
    text = text.replaceAll('{$i}', '${args[i]}');
  }
  return text;
}

/// Every key, for tests that check the table is complete.
Iterable<String> get allStringKeys => _strings.keys;
List<String>? stringRow(String key) => _strings[key];

final _logPatterns = <(RegExp, String)>[
  (RegExp(r'^Game started$'), 'logStarted'),
  (RegExp(r'^threw (\d+) three times — turn cancelled$'), 'logCancelled'),
  (RegExp(r'^threw (\d+) — needs a 1 to start$'), 'logNeedOne'),
  (RegExp(r'^threw (\d+) — throws again!$'), 'logThrewAgain'),
  (RegExp(r'^threw (\d+)$'), 'logThrew'),
  (RegExp(r'^moved (\d+)$'), 'logMoved'),
  (RegExp(r'^killed a coin$'), 'logKilled'),
  (RegExp(r'^brought a coin in$'), 'logEnterOne'),
  (RegExp(r'^brought (\d+) coins in$'), 'logEnterMany'),
  (RegExp(r'^brought a coin home \((\d+)/(\d+)\)$'), 'logHome'),
  (RegExp(r'^cannot use (.+)$'), 'logCannotUse'),
  (RegExp(r'^earns an extra throw$'), 'logExtraThrow'),
  (RegExp(r'^wins the game!$'), 'logWins'),
  (RegExp(r'^wins — everyone else left$'), 'logWinsDefault'),
  (RegExp(r'^was away — turn skipped$'), 'logSkipped'),
  (RegExp(r'^left the game$'), 'logLeft'),
  (RegExp(r'^took back the move$'), 'logTookBack'),
];

/// A line of the game log, which the rules write in English.
String localizeLog(String text) {
  if (currentLang == Lang.en) return text;
  for (final (pattern, key) in _logPatterns) {
    final m = pattern.firstMatch(text);
    if (m != null) return tr(key, [for (var i = 1; i <= m.groupCount; i++) m.group(i)]);
  }
  return text;
}

const _errorKeys = <String, String>{
  'Not your turn': 'errNotYourTurn',
  'That game has already started': 'errStarted',
  'That room is full': 'errFull',
  'You are not in a room': 'errNotInRoom',
  'Need at least two players': 'errNeedTwo',
  'Each team needs the same number of players': 'errTeams',
  'Need at least one player in each team': 'errTeams',
  'The room is busy, please try again': 'errBusy',
  'Could not create a room, please try again': 'errBusy',
  'Something went wrong on the server': 'errServer',
  'Network error, please try again': 'networkError',
  'There is no move to take back': 'errUndoNone',
  'It is too late to take that move back': 'errUndoLate',
  'Only the player who moved can take it back': 'errUndoNone',
};

/// An error message from the server or the rules.
String localizeError(String text) {
  final key = _errorKeys[text];
  if (key != null) return tr(key);
  final m = RegExp(r'^No room with code (.+)$').firstMatch(text);
  if (m != null) return tr('errNoRoom', [m.group(1)]);
  return text;
}

const Map<String, List<String>> _strings = {
  // ---- first screen
  'tagline': ['The cowrie-shell race game', 'గవ్వల ఆట', 'कौड़ियों का खेल'],
  'yourName': ['Your name', 'మీ పేరు', 'आपका नाम'],
  'typeName': ['Type your name', 'మీ పేరు రాయండి', 'अपना नाम लिखें'],
  'needName': ['Please type your name first', 'ముందు మీ పేరు రాయండి', 'पहले अपना नाम लिखें'],
  'startNew': ['Start a new game', 'కొత్త ఆట మొదలుపెట్టండి', 'नया खेल शुरू करें'],
  'startNewSub': ['Invite family and friends', 'కుటుంబాన్ని, స్నేహితులను పిలవండి', 'परिवार और दोस्तों को बुलाएँ'],
  'joinGame': ['Join a game', 'ఆటలో చేరండి', 'खेल में शामिल हों'],
  'joinGameSub': ['Enter the code you were given', 'మీకు ఇచ్చిన కోడ్ రాయండి', 'जो कोड मिला है वह लिखें'],
  'playComputer': ['Play with the computer', 'కంప్యూటర్‌తో ఆడండి', 'कंप्यूटर के साथ खेलें'],
  'playComputerSub': [
    'Play alone. No internet needed',
    'ఒక్కరే ఆడండి. ఇంటర్నెట్ వద్దు',
    'अकेले खेलें। इंटरनेट नहीं चाहिए',
  ],
  'playHere': ['Play on this device', 'ఈ ఫోన్‌లోనే ఆడండి', 'इसी फ़ोन पर खेलें'],
  'playHereSub': [
    'Share one phone. No internet needed',
    'ఒకే ఫోన్‌లో అందరూ. ఇంటర్నెట్ వద్దు',
    'एक ही फ़ोन पर सब। इंटरनेट नहीं चाहिए',
  ],
  'howToPlay': ['How to play', 'ఎలా ఆడాలి', 'कैसे खेलें'],
  'settings': ['Settings', 'సెట్టింగ్‌లు', 'सेटिंग'],
  'language': ['Language', 'భాష', 'भाषा'],
  'soundSetting': ['Sounds', 'శబ్దాలు', 'आवाज़ें'],
  'speechSetting': ['Read aloud whose turn it is', 'ఎవరి వంతో గట్టిగా చెప్పాలి', 'किसकी बारी है, बोलकर बताएँ'],
  'soundOnTip': [
    'Sound is on. Tap to turn off',
    'శబ్దం ఉంది. ఆపడానికి నొక్కండి',
    'आवाज़ चालू है। बंद करने के लिए दबाएँ',
  ],
  'soundOffTip': [
    'Sound is off. Tap to turn on',
    'శబ్దం లేదు. పెట్టడానికి నొక్కండి',
    'आवाज़ बंद है। चालू करने के लिए दबाएँ',
  ],
  'done': ['Done', 'సరే', 'ठीक है'],

  // ---- starting a game
  'howManyComputers': ['How many computer players?', 'కంప్యూటర్ ఆటగాళ్లు ఎంతమంది?', 'कंप्यूटर के कितने खिलाड़ी?'],
  'howManyTeams': ['How many teams?', 'ఎన్ని జట్లు?', 'कितनी टीमें?'],
  'playersPerTeam': ['Players in each team', 'ఒక్కో జట్టులో ఆటగాళ్లు', 'हर टीम में खिलाड़ी'],
  'teamN': ['Team {0}', 'జట్టు {0}', 'टीम {0}'],
  'createGame': ['Create the game', 'ఆట తయారు చేయండి', 'खेल बनाएँ'],
  'enterCode': ['Enter the game code', 'ఆట కోడ్ రాయండి', 'खेल का कोड लिखें'],
  'askCode': [
    'Ask the person who started the game for the 4-letter code.',
    'ఆట మొదలుపెట్టిన వారిని 4 అక్షరాల కోడ్ అడగండి.',
    'जिसने खेल शुरू किया है उससे 4 अक्षरों का कोड पूछें।',
  ],
  'joinTheGame': ['Join the game', 'ఆటలో చేరండి', 'खेल में शामिल हों'],
  'codeLength': [
    'The code has 4 letters or numbers',
    'కోడ్‌లో 4 అక్షరాలు లేదా అంకెలు ఉంటాయి',
    'कोड में 4 अक्षर या अंक होते हैं',
  ],
  'startPlaying': ['Start playing', 'ఆట మొదలుపెట్టండి', 'खेलना शुरू करें'],
  'computerName': ['Computer {0}', 'కంప్యూటర్ {0}', 'कंप्यूटर {0}'],
  'computer': ['Computer', 'కంప్యూటర్', 'कंप्यूटर'],
  'playerName': ['Player {0}', 'ఆటగాడు {0}', 'खिलाड़ी {0}'],
  'youName': ['You', 'మీరు', 'आप'],

  // ---- updates
  'checkUpdates': ['Check for updates', 'కొత్త వెర్షన్ ఉందేమో చూడండి', 'नया संस्करण देखें'],
  'checking': ['Checking…', 'చూస్తోంది…', 'देख रहा है…'],
  'version': ['Version {0}', 'వెర్షన్ {0}', 'संस्करण {0}'],
  'updateReady': ['A new version is ready ({0})', 'కొత్త వెర్షన్ సిద్ధంగా ఉంది ({0})', 'नया संस्करण तैयार है ({0})'],
  'updateHint': [
    'Press Update, then open the downloaded file to install it.',
    'అప్‌డేట్ నొక్కండి. తర్వాత డౌన్‌లోడ్ అయిన ఫైల్ తెరిచి ఇన్‌స్టాల్ చేయండి.',
    'अपडेट दबाएँ। फिर डाउनलोड हुई फ़ाइल खोलकर इंस्टॉल करें।',
  ],
  'update': ['Update', 'అప్‌డేట్', 'अपडेट'],
  'newestVersion': ['You have the newest version', 'మీ దగ్గర కొత్త వెర్షనే ఉంది', 'आपके पास सबसे नया संस्करण है'],
  'updateCheckFailed': [
    'Could not check for updates. Is the internet on?',
    'చూడలేకపోయాం. ఇంటర్నెట్ ఉందా?',
    'जाँच नहीं हो सकी। क्या इंटरनेट चालू है?',
  ],
  'getApp': ['Get the phone app', 'ఫోన్ యాప్ పొందండి', 'फ़ोन का ऐप लें'],
  'openFailed': ['Could not open the download', 'డౌన్‌లోడ్ తెరవలేకపోయాం', 'डाउनलोड नहीं खुल सका'],

  // ---- waiting room
  'gameCode': ['Game code', 'ఆట కోడ్', 'खेल का कोड'],
  'tellCode': [
    'Tell this code to the people you want to play with.',
    'మీతో ఆడాలనుకునే వారికి ఈ కోడ్ చెప్పండి.',
    'जिनके साथ खेलना है उन्हें यह कोड बताएँ।',
  ],
  'playersOf': ['Players  {0} of {1}', 'ఆటగాళ్లు  {1} లో {0}', 'खिलाड़ी  {1} में से {0}'],
  'share': ['Send invitation', 'ఆహ్వానం పంపండి', 'न्योता भेजें'],
  'copy': ['Copy', 'కాపీ', 'कॉपी'],
  'inviteCopied': [
    'Invitation copied. Paste it in a message.',
    'ఆహ్వానం కాపీ అయింది. మెసేజ్‌లో పేస్ట్ చేయండి.',
    'न्योता कॉपी हो गया। संदेश में पेस्ट करें।',
  ],
  'inviteText': [
    'Come and play Baarakatta with me. The game code is {0}. {1}',
    'నాతో బారాకట్ట ఆడటానికి రండి. ఆట కోడ్ {0}. {1}',
    'मेरे साथ बाराकट्टा खेलने आइए। खेल का कोड {0} है। {1}',
  ],
  'waitingPlayer': ['Waiting for a player…', 'ఆటగాడి కోసం ఎదురుచూస్తోంది…', 'खिलाड़ी का इंतज़ार…'],
  'you': ['you', 'మీరు', 'आप'],
  'host': ['host', 'నిర్వాహకుడు', 'मेज़बान'],
  'startTheGame': ['Start the game', 'ఆట మొదలుపెట్టండి', 'खेल शुरू करें'],
  'everyoneHere': [
    'Everyone here? Press Start the game.',
    'అందరూ వచ్చారా? ఆట మొదలుపెట్టండి నొక్కండి.',
    'सब आ गए? खेल शुरू करें दबाएँ।',
  ],
  'waitMore': [
    'Waiting for more players to join.',
    'ఇంకా ఆటగాళ్లు చేరే వరకు ఆగండి.',
    'और खिलाड़ियों के आने का इंतज़ार है।',
  ],
  'teamsUnequal': [
    'Each team needs the same number of players. Wait for one more.',
    'ప్రతి జట్టులో సమానంగా ఆటగాళ్లు ఉండాలి. ఇంకొకరు చేరాలి.',
    'हर टीम में बराबर खिलाड़ी चाहिए। एक और के आने का इंतज़ार करें।',
  ],
  'waitHost': [
    'Waiting for {0} to start the game…',
    '{0} ఆట మొదలుపెట్టే వరకు ఆగండి…',
    '{0} के खेल शुरू करने का इंतज़ार…',
  ],
  'leave': ['Leave', 'బయటకు వెళ్లండి', 'बाहर जाएँ'],

  // ---- voice chat
  'talk': ['Talk with the other players', 'మిగతా వారితో మాట్లాడండి', 'बाकी खिलाड़ियों से बात करें'],
  'voiceStarting': ['Starting voice chat…', 'మాటలు మొదలవుతున్నాయి…', 'बातचीत शुरू हो रही है…'],
  'voiceWaiting': [
    'Voice chat is on. Waiting for others to join it.',
    'మాటలు ఆన్ అయ్యాయి. మిగతా వారు చేరాలి.',
    'बातचीत चालू है। बाकी लोगों के जुड़ने का इंतज़ार।',
  ],
  'voiceMuted': [
    'You are muted. Others cannot hear you.',
    'మీ మైక్ ఆపి ఉంది. మీ మాట వారికి వినపడదు.',
    'आपका माइक बंद है। दूसरों को आपकी आवाज़ नहीं आएगी।',
  ],
  'voiceTalking': ['Talking with {0}.', '{0} తో మాట్లాడుతున్నారు.', '{0} से बात हो रही है।'],
  'onePlayer': ['1 player', '1 ఆటగాడు', '1 खिलाड़ी'],
  'nPlayers': ['{0} players', '{0} ఆటగాళ్లు', '{0} खिलाड़ियों'],
  'mute': ['Mute', 'మైక్ ఆపండి', 'माइक बंद'],
  'unmute': ['Unmute', 'మైక్ పెట్టండి', 'माइक चालू'],
  'stopVoice': ['Stop voice', 'మాటలు ఆపండి', 'बातचीत बंद'],
  'micError': [
    'Could not use the microphone. Please allow microphone access and try again.',
    'మైక్ వాడలేకపోయాం. మైక్ అనుమతి ఇచ్చి మళ్లీ ప్రయత్నించండి.',
    'माइक इस्तेमाल नहीं हो सका। माइक की अनुमति देकर फिर कोशिश करें।',
  ],
  'voiceError': [
    'Could not connect the voice chat. Please try again.',
    'మాటలు కలవలేదు. మళ్లీ ప్రయత్నించండి.',
    'बातचीत नहीं जुड़ सकी। फिर कोशिश करें।',
  ],

  // ---- playing
  'yourTurn': ['It is your turn', 'ఇప్పుడు మీ వంతు', 'अब आपकी बारी है'],
  'nameTurn': ['{0}, it is your turn', '{0}, ఇప్పుడు మీ వంతు', '{0}, अब आपकी बारी है'],
  'anotherThrow': ['You get another throw!', 'మీకు మరో వేటు వచ్చింది!', 'आपको एक और चाल मिली!'],
  'needOne': ['Throw a 1 to start', 'మొదలుపెట్టడానికి 1 పడాలి', 'शुरू करने के लिए 1 आना चाहिए'],
  'throwOrMove': [
    'Throw again, or move a coin first',
    'మళ్లీ వేయండి, లేదా ముందు పావు కదపండి',
    'फिर फेंकें, या पहले गोटी चलें',
  ],
  'waitThrowing': ['Wait. {0} is throwing…', 'ఆగండి. {0} గవ్వలు వేస్తున్నారు…', 'रुकिए। {0} कौड़ियाँ फेंक रहे हैं…'],
  'waitMoving': ['Wait. {0} is moving…', 'ఆగండి. {0} పావు కదుపుతున్నారు…', 'रुकिए। {0} गोटी चल रहे हैं…'],
  'tapPiece': [
    'Tap the glowing coin you want to move',
    'కదపాలనుకున్న మెరిసే పావును నొక్కండి',
    'जो चमकती गोटी चलनी है उसे दबाएँ',
  ],
  'pressButton': ['Press the button below', 'కింద ఉన్న బటన్ నొక్కండి', 'नीचे का बटन दबाएँ'],
  'pressOrTap': [
    'Press the button, or tap another glowing coin',
    'బటన్ నొక్కండి, లేదా మరో మెరిసే పావును నొక్కండి',
    'बटन दबाएँ, या कोई और चमकती गोटी दबाएँ',
  ],
  'nameSays': ['{0}: {1}', '{0}: {1}', '{0}: {1}'],
  'throw': ['Throw', 'గవ్వలు వేయండి', 'कौड़ियाँ फेंकें'],
  'throwAgain': ['Throw again', 'మళ్లీ వేయండి', 'फिर फेंकें'],
  'moveOne': ['Move 1 step', '1 గడి కదపండి', '1 खाना चलें'],
  'moveSteps': ['Move {0} steps', '{0} గడులు కదపండి', '{0} खाने चलें'],
  'bringOne': ['Bring a coin in', 'ఒక పావును లోపలికి తీసుకురండి', 'एक गोटी अंदर लाएँ'],
  'bringAll': ['Bring all coins in', 'పావులన్నీ లోపలికి తీసుకురండి', 'सारी गोटियाँ अंदर लाएँ'],
  'chooseThrow': ['Choose which throw to use', 'ఏ వేటు వాడాలో ఎంచుకోండి', 'कौन सी चाल चलनी है, चुनें'],
  'throwsToUse': ['Throws to use', 'వాడాల్సిన వేట్లు', 'बची हुई चालें'],
  'thrown': ['Thrown {0}', 'పడింది {0}', '{0} आया'],
  'coinsLine': ['{0} home · {1} out', 'ఇంట్లో {0} · బయట {1}', 'घर {0} · बाहर {1}'],
  'homeLine': ['{0} of {1} home', 'ఇంట్లో {0} / {1}', 'घर में {0} / {1}'],
  'throwsNow': ['{0} throws', '{0} వేస్తారు', '{0} फेंकेंगे'],
  'away': ['Away', 'లేరు', 'मौजूद नहीं'],
  'nameYou': ['{0} (you)', '{0} (మీరు)', '{0} (आप)'],
  'takeBack': ['Take back the move', 'ఆ ఎత్తు వెనక్కి తీసుకోండి', 'चाल वापस लें'],
  'tookBack': ['{0} took back the move', '{0} ఎత్తు వెనక్కి తీసుకున్నారు', '{0} ने चाल वापस ली'],
  'won': ['{0} won!', '{0} గెలిచారు!', '{0} जीत गए!'],
  'youWon': ['You won!', 'మీరు గెలిచారు!', 'आप जीत गए!'],
  'everyoneLeft': ['Everyone else left the game.', 'మిగతా వారంతా ఆట వదిలి వెళ్లారు.', 'बाकी सब खेल छोड़कर चले गए।'],
  'allHome': [
    'All six coins reached the centre.',
    'ఆరు పావులూ మధ్య గడికి చేరాయి.',
    'छहों गोटियाँ बीच के खाने में पहुँच गईं।',
  ],
  'playAgain': ['Play again', 'మళ్లీ ఆడండి', 'फिर से खेलें'],
  'hostCanStart': [
    'The host can start another game.',
    'నిర్వాహకుడు మరో ఆట మొదలుపెట్టవచ్చు.',
    'मेज़बान दूसरा खेल शुरू कर सकते हैं।',
  ],
  'and': [' and ', ', ', ' और '],
  'reconnecting': ['Reconnecting…', 'మళ్లీ కలుస్తోంది…', 'फिर से जुड़ रहा है…'],
  'leaveQ': ['Leave the game?', 'ఆట వదిలి వెళ్లాలా?', 'खेल छोड़ना है?'],
  'abandonQ': ['Stop this game?', 'ఈ ఆట ఆపాలా?', 'यह खेल बंद करना है?'],
  'othersContinue': [
    'The others can keep playing without you.',
    'మీరు లేకున్నా మిగతా వారు ఆడవచ్చు.',
    'बाकी लोग आपके बिना खेलते रह सकते हैं।',
  ],
  'stay': ['Stay', 'ఉండండి', 'रुकें'],
  'capturedYours': ['{0} killed your coin!', '{0} మీ పావును చంపారు!', '{0} ने आपकी गोटी काट दी!'],
  'capturedMine': ['Killed!', 'పావును చంపారు!', 'गोटी काट दी!'],
  'capturedOther': ['{0} killed a coin', '{0} ఒక పావును చంపారు', '{0} ने एक गोटी काटी'],
  'turnCancelled': [
    '{0} threw {1} three times. The turn is cancelled',
    '{0} కి {1} మూడుసార్లు పడింది. వంతు రద్దయింది',
    '{0} का {1} तीन बार आया। बारी रद्द हो गई',
  ],
  'networkError': [
    'Network error, please try again',
    'ఇంటర్నెట్ సమస్య. మళ్లీ ప్రయత్నించండి',
    'इंटरनेट की दिक्कत। फिर कोशिश करें',
  ],

  // ---- spoken aloud
  'sayYourTurn': ['Your turn', 'మీ వంతు', 'आपकी बारी'],
  'sayNameTurn': ['{0}, your turn', '{0}, మీ వంతు', '{0}, आपकी बारी'],
  'sayThrew': ['{0} threw {1}', '{0} కి {1} పడింది', '{0} का {1} आया'],
  'sayYouThrew': ['You threw {0}', 'మీకు {0} పడింది', 'आपका {0} आया'],
  'sayWon': ['{0} won the game', '{0} ఆట గెలిచారు', '{0} खेल जीत गए'],

  // ---- game log (written by the rules in English)
  'logStarted': ['Game started', 'ఆట మొదలైంది', 'खेल शुरू हुआ'],
  'logThrew': ['threw {0}', 'కి {0} పడింది', 'का {0} आया'],
  'logThrewAgain': ['threw {0} — throws again!', 'కి {0} పడింది — మరో వేటు!', 'का {0} आया — एक और चाल!'],
  'logNeedOne': [
    'threw {0} — needs a 1 to start',
    'కి {0} పడింది — మొదలుపెట్టడానికి 1 కావాలి',
    'का {0} आया — शुरू करने के लिए 1 चाहिए',
  ],
  'logCancelled': [
    'threw {0} three times — turn cancelled',
    'కి {0} మూడుసార్లు పడింది — వంతు రద్దు',
    'का {0} तीन बार आया — बारी रद्द',
  ],
  'logMoved': ['moved {0}', '{0} గడులు కదిపారు', '{0} खाने चले'],
  'logKilled': ['killed a coin', 'ఒక పావును చంపారు', 'ने एक गोटी काटी'],
  'logEnterOne': ['brought a coin in', 'ఒక పావును లోపలికి తెచ్చారు', 'एक गोटी अंदर लाए'],
  'logEnterMany': ['brought {0} coins in', '{0} పావులను లోపలికి తెచ్చారు', '{0} गोटियाँ अंदर लाए'],
  'logHome': ['brought a coin home ({0}/{1})', 'ఒక పావును ఇంటికి చేర్చారు ({0}/{1})', 'की एक गोटी घर पहुँची ({0}/{1})'],
  'logCannotUse': ['cannot use {0}', '{0} వాడలేరు', '{0} नहीं चल सकते'],
  'logExtraThrow': ['earns an extra throw', 'కి మరో వేటు వచ్చింది', 'को एक और चाल मिली'],
  'logWins': ['wins the game!', 'ఆట గెలిచారు!', 'खेल जीत गए!'],
  'logWinsDefault': ['wins — everyone else left', 'గెలిచారు — మిగతా వారు వెళ్లిపోయారు', 'जीत गए — बाकी सब चले गए'],
  'logSkipped': ['was away — turn skipped', 'లేరు — వంతు దాటిపోయింది', 'मौजूद नहीं — बारी निकल गई'],
  'logLeft': ['left the game', 'ఆట వదిలి వెళ్లారు', 'खेल छोड़ गए'],
  'logTookBack': ['took back the move', 'ఎత్తు వెనక్కి తీసుకున్నారు', 'ने चाल वापस ली'],

  // ---- errors from the server
  'errNotYourTurn': ['Not your turn', 'ఇది మీ వంతు కాదు', 'यह आपकी बारी नहीं है'],
  'errStarted': ['That game has already started', 'ఆ ఆట ఇప్పటికే మొదలైంది', 'वह खेल पहले ही शुरू हो चुका है'],
  'errFull': ['That game is full', 'ఆ ఆటలో చోటు లేదు', 'उस खेल में जगह नहीं है'],
  'errNotInRoom': ['You are not in a game', 'మీరు ఏ ఆటలోనూ లేరు', 'आप किसी खेल में नहीं हैं'],
  'errNeedTwo': ['Need at least two players', 'కనీసం ఇద్దరు కావాలి', 'कम से कम दो खिलाड़ी चाहिए'],
  'errTeams': [
    'Each team needs the same number of players',
    'ప్రతి జట్టులో సమానంగా ఆటగాళ్లు ఉండాలి',
    'हर टीम में बराबर खिलाड़ी चाहिए',
  ],
  'errBusy': ['Please try again', 'మళ్లీ ప్రయత్నించండి', 'फिर कोशिश करें'],
  'errServer': [
    'Something went wrong. Please try again',
    'ఏదో తప్పు జరిగింది. మళ్లీ ప్రయత్నించండి',
    'कुछ गड़बड़ हुई। फिर कोशिश करें',
  ],
  'errNoRoom': ['There is no game with the code {0}', '{0} కోడ్‌తో ఆట లేదు', '{0} कोड वाला कोई खेल नहीं है'],
  'errUndoNone': [
    'There is no move to take back',
    'వెనక్కి తీసుకోవడానికి ఎత్తు లేదు',
    'वापस लेने के लिए कोई चाल नहीं है',
  ],
  'errUndoLate': [
    'It is too late to take that move back',
    'ఆ ఎత్తు వెనక్కి తీసుకోవడానికి ఆలస్యమైంది',
    'वह चाल वापस लेने में देर हो गई',
  ],

  // ---- how to play
  'help1t': ['Teams.', 'జట్లు.', 'टीमें।'],
  'help1': [
    'Two or four teams play, with the same number of players in each. A team shares six coins, and its players take turns to throw.',
    'రెండు లేదా నాలుగు జట్లు ఆడతాయి. ప్రతి జట్టులో సమానంగా ఆటగాళ్లు ఉండాలి. ఒక జట్టుకు ఆరు పావులు ఉంటాయి. జట్టులోని వారు వంతుల వారీగా గవ్వలు వేస్తారు.',
    'दो या चार टीमें खेलती हैं, और हर टीम में बराबर खिलाड़ी होते हैं। एक टीम की छह गोटियाँ होती हैं, और उसके खिलाड़ी बारी-बारी से कौड़ियाँ फेंकते हैं।',
  ],
  'help2t': ['Throwing.', 'గవ్వలు వేయడం.', 'कौड़ियाँ फेंकना।'],
  'help2': [
    'Six cowrie shells are thrown. Count the shells with the mouth up: that is your number, 1 to 6. If none are up it is 12. A 1, 5, 6 or 12 lets you throw again. The same number three times running cancels the whole turn, unless you moved a coin in between.',
    'ఆరు గవ్వలు వేస్తారు. నోరు పైకి ఉన్న గవ్వలు లెక్కపెట్టండి: అదే మీ అంకె, 1 నుంచి 6. ఒక్కటీ పైకి లేకపోతే 12. 1, 5, 6 లేదా 12 పడితే మరోసారి వేయవచ్చు. ఒకే అంకె వరుసగా మూడుసార్లు పడితే వంతు మొత్తం రద్దవుతుంది. మధ్యలో ఒక పావు కదిపి ఉంటే రద్దు కాదు.',
    'छह कौड़ियाँ फेंकी जाती हैं। जिन कौड़ियों का मुँह ऊपर है उन्हें गिनें: वही आपका अंक है, 1 से 6। एक भी ऊपर न हो तो 12। 1, 5, 6 या 12 आने पर फिर फेंक सकते हैं। एक ही अंक लगातार तीन बार आए तो पूरी बारी रद्द हो जाती है, जब तक बीच में कोई गोटी न चली हो।',
  ],
  'help3t': ['Starting.', 'మొదలుపెట్టడం.', 'शुरुआत।'],
  'help3': [
    'All coins begin outside the board. You cannot move anything until you yourself throw a 1. A 1 brings one coin to your home square, the crossed square in the middle of your side. A 5 brings in every coin that is outside.',
    'పావులన్నీ మొదట బల్ల బయట ఉంటాయి. మీకు స్వయంగా 1 పడే వరకు ఏ పావునూ కదపలేరు. 1 పడితే ఒక పావు మీ ఇంటి గడికి వస్తుంది. అది మీ వైపు మధ్యలో ఉన్న ఇంటూ గుర్తు గడి. 5 పడితే బయట ఉన్న పావులన్నీ లోపలికి వస్తాయి.',
    'सारी गोटियाँ पहले बिसात के बाहर रहती हैं। जब तक आपका अपना 1 न आए, आप कोई गोटी नहीं चल सकते। 1 आने पर एक गोटी आपके घर में आती है, जो आपकी तरफ़ बीच में क्रॉस वाला खाना है। 5 आने पर बाहर की सारी गोटियाँ अंदर आ जाती हैं।',
  ],
  'help4t': ['The route.', 'దారి.', 'रास्ता।'],
  'help4': [
    'Go round the outer ring until the square just before your home. Step diagonally onto the crossed corner of the middle ring and go round it the other way. Step in to the inner ring, go round it, then step into the centre. 48 steps in all.',
    'బయటి వలయం చుట్టి మీ ఇంటికి ముందు గడి వరకు రండి. అక్కడి నుంచి ఐమూలగా మధ్య వలయం మూలలోని ఇంటూ గడికి వెళ్లి, ఆ వలయాన్ని వ్యతిరేక దిశలో చుట్టండి. తర్వాత లోపలి వలయానికి దిగి దాన్ని చుట్టి మధ్య గడికి చేరండి. మొత్తం 48 గడులు.',
    'बाहरी घेरे में अपने घर से ठीक पहले वाले खाने तक जाएँ। वहाँ से तिरछे बीच के घेरे के क्रॉस वाले कोने पर जाएँ और उस घेरे का उल्टी दिशा में चक्कर लगाएँ। फिर भीतरी घेरे में उतरें, उसका चक्कर लगाएँ और बीच के खाने में पहुँचें। कुल 48 खाने।',
  ],
  'help5t': ['One coin to a square.', 'ఒక గడిలో ఒకే పావు.', 'एक खाने में एक गोटी।'],
  'help5': [
    'A plain square holds only one coin. The thirteen crossed squares are safe: any number of coins can share them, and nobody can be killed there.',
    'మామూలు గడిలో ఒకే పావు ఉండాలి. ఇంటూ గుర్తు ఉన్న పదమూడు గడులు క్షేమం: అక్కడ ఎన్ని పావులైనా ఉండవచ్చు, ఎవరినీ చంపలేరు.',
    'सादे खाने में सिर्फ़ एक गोटी रह सकती है। क्रॉस वाले तेरह खाने सुरक्षित हैं: वहाँ कितनी भी गोटियाँ बैठ सकती हैं, और कोई गोटी नहीं कटती।',
  ],
  'help6t': ['Killing.', 'చంపడం.', 'गोटी काटना।'],
  'help6': [
    'Land on another team\'s coin on a plain square to kill it: it goes back outside. If you can kill, you must, and you get another throw. Your team must kill once before any of its coins may leave the outer ring.',
    'మామూలు గడిలో ఉన్న వేరే జట్టు పావు మీదకు చేరితే అది చచ్చి బయటకు వెళ్తుంది. చంపే అవకాశం ఉంటే తప్పక చంపాలి, చంపితే మరో వేటు వస్తుంది. మీ పావులు బయటి వలయం దాటాలంటే మీ జట్టు ముందు ఒక్కసారైనా చంపాలి.',
    'सादे खाने में खड़ी दूसरी टीम की गोटी पर पहुँचें तो वह कटकर बाहर चली जाती है। काटने का मौका हो तो काटना ज़रूरी है, और काटने पर एक और चाल मिलती है। आपकी गोटियाँ बाहरी घेरा तभी छोड़ सकती हैं जब आपकी टीम एक बार गोटी काट चुकी हो।',
  ],
  'help7t': ['Winning.', 'గెలవడం.', 'जीतना।'],
  'help7': [
    'The centre needs the exact number. The first team to bring all six coins to the centre wins. Your last coin may not stop one step from the centre.',
    'మధ్య గడికి చేరడానికి సరిగ్గా సరిపోయే అంకె పడాలి. ఆరు పావులనూ ముందుగా మధ్యకు చేర్చిన జట్టు గెలుస్తుంది. మీ చివరి పావు మధ్య గడికి ఒక్క గడి ముందు ఆగకూడదు.',
    'बीच के खाने में पहुँचने के लिए ठीक उतना ही अंक आना चाहिए। जो टीम सबसे पहले अपनी छहों गोटियाँ बीच में पहुँचा दे वह जीतती है। आपकी आख़िरी गोटी बीच से ठीक एक खाना पहले नहीं रुक सकती।',
  ],
  'helpHow': [
    'Press Throw. Then tap the glowing coin you want to move and press the button below the shells.',
    'గవ్వలు వేయండి నొక్కండి. తర్వాత కదపాలనుకున్న మెరిసే పావును నొక్కి, గవ్వల కింద ఉన్న బటన్ నొక్కండి.',
    'कौड़ियाँ फेंकें दबाएँ। फिर जो चमकती गोटी चलनी है उसे दबाकर कौड़ियों के नीचे वाला बटन दबाएँ।',
  ],
};
