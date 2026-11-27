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
  (RegExp(r'^threw (\d+) — throws again!$'), 'logThrewAgain'),
  (RegExp(r'^threw (\d+)$'), 'logThrew'),
  (RegExp(r'^moved (\d+)$'), 'logMoved'),
  (RegExp(r'^captured a piece of (.+)$'), 'logCapturedOne'),
  (RegExp(r'^captured (\d+) pieces of (.+)$'), 'logCapturedMany'),
  (RegExp(r'^brought a piece home \((\d+)/(\d+)\)$'), 'logHome'),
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
  'startNewSub': [
    'Invite family and friends with a code',
    'కోడ్‌తో కుటుంబాన్ని, స్నేహితులను పిలవండి',
    'कोड देकर परिवार और दोस्तों को बुलाएँ',
  ],
  'joinGame': ['Join a game', 'ఆటలో చేరండి', 'खेल में शामिल हों'],
  'joinGameSub': ['Enter the code someone gave you', 'మీకు ఇచ్చిన కోడ్ రాయండి', 'जो कोड आपको मिला है वह लिखें'],
  'playComputer': ['Play against the computer', 'కంప్యూటర్‌తో ఆడండి', 'कंप्यूटर के साथ खेलें'],
  'playComputerSub': [
    'Play by yourself. No internet needed',
    'ఒక్కరే ఆడండి. ఇంటర్నెట్ అవసరం లేదు',
    'अकेले खेलें। इंटरनेट की ज़रूरत नहीं',
  ],
  'playHere': ['Play on this device', 'ఈ ఫోన్‌లోనే ఆడండి', 'इसी फ़ोन पर खेलें'],
  'playHereSub': [
    'Pass it around the room. No internet needed',
    'ఫోన్‌ను ఒకరి నుంచి ఒకరికి ఇవ్వండి. ఇంటర్నెట్ అవసరం లేదు',
    'फ़ोन एक-दूसरे को देते जाएँ। इंटरनेट की ज़रूरत नहीं',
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
  'howManyPlayers': ['How many players?', 'ఎంతమంది ఆడతారు?', 'कितने लोग खेलेंगे?'],
  'howManyComputers': ['How many computer players?', 'కంప్యూటర్ ఆటగాళ్లు ఎంతమంది?', 'कंप्यूटर के कितने खिलाड़ी?'],
  'changeRules': ['Change the rules', 'నియమాలు మార్చండి', 'नियम बदलें'],
  'usualRules': [
    'The usual rules are already chosen',
    'మామూలు నియమాలు ముందే ఎంచి ఉన్నాయి',
    'आम नियम पहले से चुने हुए हैं',
  ],
  'piecesEach': ['Pieces each', 'ఒక్కొక్కరికి పావులు', 'हर खिलाड़ी की गोटियाँ'],
  'partners': [
    'Play as partners (opposite players together)',
    'జట్లుగా ఆడాలి (ఎదురెదురు వారు ఒక జట్టు)',
    'जोड़ी में खेलें (आमने-सामने वाले साथी)',
  ],
  'mustCapture': [
    'Must capture a piece before going to the inner squares',
    'లోపలి గడులకు వెళ్లే ముందు ఒక పావును చంపాలి',
    'अंदर के खानों में जाने से पहले एक गोटी काटनी होगी',
  ],
  'extraThrowRule': ['Extra throw after a capture', 'పావును చంపితే మరో వేటు', 'गोटी काटने पर एक और चाल'],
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
  'getApp': [
    'Get the app for Android or Windows',
    'ఆండ్రాయిడ్ లేదా విండోస్ యాప్ పొందండి',
    'एंड्रॉइड या विंडोज़ का ऐप लें',
  ],
  'openFailed': ['Could not open the download', 'డౌన్‌లోడ్ తెరవలేకపోయాం', 'डाउनलोड नहीं खुल सका'],

  // ---- waiting room
  'gameCode': ['Game code', 'ఆట కోడ్', 'खेल का कोड'],
  'tellCode': [
    'Tell this code to the people you want to play with.',
    'మీతో ఆడాలనుకునే వారికి ఈ కోడ్ చెప్పండి.',
    'जिनके साथ खेलना है उन्हें यह कोड बताएँ।',
  ],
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
  'playersOf': ['Players  {0} of {1}', 'ఆటగాళ్లు  {1} లో {0}', 'खिलाड़ी  {1} में से {0}'],
  'waitingPlayer': ['Waiting for a player…', 'ఆటగాడి కోసం ఎదురుచూస్తోంది…', 'खिलाड़ी का इंतज़ार…'],
  'you': ['you', 'మీరు', 'आप'],
  'host': ['host', 'నిర్వాహకుడు', 'मेज़बान'],
  'nPieces': ['{0} pieces each', 'ఒక్కొక్కరికి {0} పావులు', 'हर एक की {0} गोटियाँ'],
  'optPartners': ['partners', 'జట్లు', 'जोड़ी'],
  'optFreeEntry': ['free entry to the inner squares', 'లోపలికి నేరుగా వెళ్లవచ్చు', 'अंदर सीधे जा सकते हैं'],
  'optNoBonus': ['no extra throw for a capture', 'చంపినా మరో వేటు లేదు', 'काटने पर और चाल नहीं'],
  'startTheGame': ['Start the game', 'ఆట మొదలుపెట్టండి', 'खेल शुरू करें'],
  'everyoneHere': [
    'Everyone here? Press Start the game.',
    'అందరూ వచ్చారా? ఆట మొదలుపెట్టండి నొక్కండి.',
    'सब आ गए? खेल शुरू करें दबाएँ।',
  ],
  'waitMore': [
    'Waiting for at least one more player to join.',
    'ఇంకా ఒక్కరైనా చేరే వరకు ఆగండి.',
    'कम से कम एक और खिलाड़ी के आने का इंतज़ार है।',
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
  'waitThrowing': ['Wait. {0} is throwing…', 'ఆగండి. {0} గవ్వలు వేస్తున్నారు…', 'रुकिए। {0} कौड़ियाँ फेंक रहे हैं…'],
  'waitMoving': ['Wait. {0} is moving…', 'ఆగండి. {0} పావు కదుపుతున్నారు…', 'रुकिए। {0} गोटी चल रहे हैं…'],
  'tapPiece': [
    'Tap the glowing piece you want to move',
    'కదపాలనుకున్న మెరిసే పావును నొక్కండి',
    'जो चमकती गोटी चलनी है उसे दबाएँ',
  ],
  'pressMove': ['Press Move', 'కదపండి నొక్కండి', 'चलें दबाएँ'],
  'pressMoveOr': [
    'Press Move, or tap another glowing piece',
    'కదపండి నొక్కండి, లేదా మరో మెరిసే పావును నొక్కండి',
    'चलें दबाएँ, या कोई और चमकती गोटी दबाएँ',
  ],
  'nameSays': ['{0}: {1}', '{0}: {1}', '{0}: {1}'],
  'throw': ['Throw', 'గవ్వలు వేయండి', 'कौड़ियाँ फेंकें'],
  'move': ['Move', 'కదపండి', 'चलें'],
  'moveOne': ['Move 1 step', '1 గడి కదపండి', '1 खाना चलें'],
  'moveSteps': ['Move {0} steps', '{0} గడులు కదపండి', '{0} खाने चलें'],
  'chooseThrow': ['Choose which throw to use', 'ఏ వేటు వాడాలో ఎంచుకోండి', 'कौन सी चाल चलनी है, चुनें'],
  'throwsToUse': ['Throws to use', 'వాడాల్సిన వేట్లు', 'बची हुई चालें'],
  'thrown': ['Thrown {0}', 'పడింది {0}', '{0} आया'],
  'homeCount': ['{0} of {1} home', 'ఇంట్లో {0} / {1}', 'घर में {0} / {1}'],
  'away': ['Away', 'లేరు', 'मौजूद नहीं'],
  'nameYou': ['{0} (you)', '{0} (మీరు)', '{0} (आप)'],
  'takeBack': ['Take back the move', 'ఆ ఎత్తు వెనక్కి తీసుకోండి', 'चाल वापस लें'],
  'tookBack': ['{0} took back the move', '{0} ఎత్తు వెనక్కి తీసుకున్నారు', '{0} ने चाल वापस ली'],
  'won': ['{0} won!', '{0} గెలిచారు!', '{0} जीत गए!'],
  'youWon': ['You won!', 'మీరు గెలిచారు!', 'आप जीत गए!'],
  'everyoneLeft': ['Everyone else left the game.', 'మిగతా వారంతా ఆట వదిలి వెళ్లారు.', 'बाकी सब खेल छोड़कर चले गए।'],
  'allHome': [
    'All the pieces reached the centre.',
    'పావులన్నీ మధ్య గడికి చేరాయి.',
    'सारी गोटियाँ बीच के खाने में पहुँच गईं।',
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
  'capturedYours': ['{0} captured your piece!', '{0} మీ పావును చంపారు!', '{0} ने आपकी गोटी काट दी!'],
  'capturedMine': ['Captured!', 'పావును చంపారు!', 'गोटी काट दी!'],
  'capturedOther': ['{0} captured a piece', '{0} ఒక పావును చంపారు', '{0} ने एक गोटी काटी'],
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
  'logMoved': ['moved {0}', '{0} గడులు కదిపారు', '{0} खाने चले'],
  'logCapturedOne': ['captured a piece of {0}', '{0} పావును చంపారు', 'ने {0} की गोटी काटी'],
  'logCapturedMany': ['captured {0} pieces of {1}', '{1} పావులు {0} చంపారు', 'ने {1} की {0} गोटियाँ काटीं'],
  'logHome': [
    'brought a piece home ({0}/{1})',
    'ఒక పావును ఇంటికి చేర్చారు ({0}/{1})',
    'की एक गोटी घर पहुँची ({0}/{1})',
  ],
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
  'help1t': ['The board.', 'బల్ల.', 'बिसात।'],
  'help1': [
    '7×7 squares in three rings. Your pieces start on your home square, the crossed square in the middle of your side.',
    'మూడు వలయాలుగా 7×7 గడులు. మీ పావులు మీ ఇంటి గడిలో మొదలవుతాయి. అది మీ వైపు మధ్యలో ఉన్న ఇంటూ గుర్తు గడి.',
    'तीन घेरों में 7×7 खाने। आपकी गोटियाँ आपके घर से शुरू होती हैं, जो आपकी तरफ़ बीच में क्रॉस वाला खाना है।',
  ],
  'help2t': ['The route.', 'దారి.', 'रास्ता।'],
  'help2': [
    'Go once around the outer ring and return home. Step in and go around the middle ring the other way. Step in again, go around the inner ring, then step into the centre. 51 steps in all.',
    'బయటి వలయం ఒకసారి చుట్టి ఇంటికి రండి. లోపలికి దిగి మధ్య వలయాన్ని వ్యతిరేక దిశలో చుట్టండి. మళ్లీ లోపలికి దిగి లోపలి వలయం చుట్టి మధ్య గడికి చేరండి. మొత్తం 51 గడులు.',
    'बाहरी घेरे का एक चक्कर लगाकर घर लौटें। अंदर उतरकर बीच के घेरे का उल्टी दिशा में चक्कर लगाएँ। फिर अंदर उतरें, भीतरी घेरे का चक्कर लगाएँ और बीच के खाने में पहुँचें। कुल 51 खाने।',
  ],
  'help3t': ['Throwing.', 'గవ్వలు వేయడం.', 'कौड़ियाँ फेंकना।'],
  'help3': [
    'Six cowrie shells are thrown. Count the shells with the mouth up: that is your move, 1 to 6. If none are up it is bara: 12. A 6 or a 12 lets you throw again, and you may use each number on a different piece.',
    'ఆరు గవ్వలు వేస్తారు. నోరు పైకి ఉన్న గవ్వలు లెక్కపెట్టండి: అదే మీ ఎత్తు, 1 నుంచి 6. ఒక్కటీ పైకి లేకపోతే అది బారా: 12. 6 లేదా 12 పడితే మరోసారి వేయవచ్చు. ఒక్కో అంకెను ఒక్కో పావుకు వాడవచ్చు.',
    'छह कौड़ियाँ फेंकी जाती हैं। जिन कौड़ियों का मुँह ऊपर है उन्हें गिनें: वही आपकी चाल है, 1 से 6। एक भी ऊपर न हो तो बारा: 12। 6 या 12 आने पर फिर फेंक सकते हैं, और हर अंक अलग गोटी पर चल सकते हैं।',
  ],
  'help4t': ['Capturing.', 'చంపడం.', 'गोटी काटना।'],
  'help4': [
    "Land exactly on another player's piece on a plain square to send it back to its home. A capture earns an extra throw.",
    'మామూలు గడిలో ఉన్న ఎదుటి వారి పావు మీదకు సరిగ్గా చేరితే అది తన ఇంటికి వెళ్లిపోతుంది. చంపితే మరో వేటు వస్తుంది.',
    'सादे खाने में खड़ी दूसरे की गोटी पर ठीक पहुँचें तो वह अपने घर लौट जाती है। गोटी काटने पर एक और चाल मिलती है।',
  ],
  'help5t': ['Safe squares.', 'క్షేమ గడులు.', 'सुरक्षित खाने।'],
  'help5': [
    'The thirteen crossed squares are safe: nobody can be captured there, and pieces may share them.',
    'ఇంటూ గుర్తు ఉన్న పదమూడు గడులు క్షేమం: అక్కడ ఎవరినీ చంపలేరు. అక్కడ పావులు కలిసి ఉండవచ్చు.',
    'क्रॉस वाले तेरह खाने सुरक्षित हैं: वहाँ कोई गोटी नहीं कटती, और गोटियाँ साथ बैठ सकती हैं।',
  ],
  'help6t': ['Getting inside.', 'లోపలికి వెళ్లడం.', 'अंदर जाना।'],
  'help6': [
    'You must capture at least one piece before any of your pieces may leave the outer ring.',
    'మీ పావులు బయటి వలయం దాటాలంటే ముందు కనీసం ఒక పావును చంపాలి.',
    'आपकी गोटियाँ बाहरी घेरा तभी छोड़ सकती हैं जब आप कम से कम एक गोटी काट चुके हों।',
  ],
  'help7t': ['Winning.', 'గెలవడం.', 'जीतना।'],
  'help7': [
    'The centre needs an exact throw. The first player to bring every piece to the centre wins. With partners, both must finish.',
    'మధ్య గడికి చేరడానికి సరిగ్గా సరిపోయే అంకె పడాలి. పావులన్నీ ముందుగా మధ్యకు చేర్చిన వారు గెలుస్తారు. జట్లుగా ఆడితే ఇద్దరూ పూర్తి చేయాలి.',
    'बीच के खाने में पहुँचने के लिए ठीक उतना ही अंक आना चाहिए। जो सबसे पहले अपनी सारी गोटियाँ बीच में पहुँचा दे वह जीतता है। जोड़ी में दोनों को पूरा करना होता है।',
  ],
  'helpHow': [
    'Press Throw. Then tap the glowing piece you want to move and press Move.',
    'గవ్వలు వేయండి నొక్కండి. తర్వాత కదపాలనుకున్న మెరిసే పావును నొక్కి, కదపండి నొక్కండి.',
    'कौड़ियाँ फेंकें दबाएँ। फिर जो चमकती गोटी चलनी है उसे दबाकर चलें दबाएँ।',
  ],
};
