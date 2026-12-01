// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Tamil (`ta`).
class AppLocalizationsTa extends AppLocalizations {
  AppLocalizationsTa([String locale = 'ta']) : super(locale);

  @override
  String get appName => 'வாக்கு';

  @override
  String get tagline => 'சொல்லுங்க. ரெண்டு பேரும் சரி சொன்னா, எழுதியாச்சு.';

  @override
  String get pickLanguage => 'உங்க மொழி';

  @override
  String get phoneNumber => 'ஃபோன் நம்பர்';

  @override
  String get sendCode => 'கோடு அனுப்பு';

  @override
  String enterCode(String phone) {
    return '$phone-க்கு வந்த கோடை போடுங்க';
  }

  @override
  String get smsCode => '6 இலக்க கோடு';

  @override
  String get signIn => 'உள்ளே போ';

  @override
  String get changeNumber => 'நம்பரை மாத்து';

  @override
  String get signOut => 'வெளியேறு';

  @override
  String get badPhone => '10 இலக்க மொபைல் நம்பர் போடுங்க';

  @override
  String get badCode =>
      'கோடு தப்பு, இல்லனா பழசு. பாருங்க, இல்லனா புதுசு வாங்குங்க.';

  @override
  String get tooMany =>
      'ரொம்ப தடவை முயற்சி பண்ணியாச்சு. கொஞ்சம் கழிச்சு பாருங்க.';

  @override
  String get offline =>
      'வாக்கை தொட முடியல. இன்டர்நெட் பார்த்து மறுபடி பண்ணுங்க.';

  @override
  String failed(String reason) {
    return 'நடக்கல: $reason';
  }

  @override
  String get tryAgain => 'மறுபடி பண்ணு';

  @override
  String get counterMode => 'கடையில வியாபாரம்';

  @override
  String get counterModeHint => 'ரெண்டு பேரும் இதே ஃபோன்ல';

  @override
  String get callMode => 'ஃபோன்ல வியாபாரம்';

  @override
  String get callModeHint => 'அவங்க ஃபோன்ல இருந்து';

  @override
  String get joinWithCode => 'கோடு வெச்சு சேரு';

  @override
  String get joinCode => 'சேர கோடு';

  @override
  String get join => 'சேரு';

  @override
  String get recentDeals => 'முந்தைய வியாபாரம்';

  @override
  String get noDeals => 'இன்னும் எதுவும் இல்ல. ஆரம்பிங்க, இங்க வரும்.';

  @override
  String get ownerView => 'முதலாளி';

  @override
  String get noBusiness =>
      'இந்த நம்பர் எந்த கடையோடவும் சேரல. கோடு வெச்சு சேரலாம்.';

  @override
  String get whoIsBuying => 'யார் வாங்குறாங்க?';

  @override
  String get newBuyer => 'புது ஆள்';

  @override
  String get buyerName => 'வாங்குறவர் பேர்';

  @override
  String get buyerPhone => 'வாங்குறவர் ஃபோன்';

  @override
  String get needName => 'வாங்குறவர் பேர் போடுங்க';

  @override
  String get youSpeak => 'நீங்க பேசுறது';

  @override
  String get theySpeak => 'அவங்க பேசுறது';

  @override
  String get startDeal => 'வியாபாரம் ஆரம்பி';

  @override
  String get startCall => 'கால் ஆரம்பி';

  @override
  String get shareCode => 'இந்த கோடை சொல்லுங்க, இல்லனா லிங்க் அனுப்புங்க';

  @override
  String get shareLink => 'லிங்க் அனுப்பு';

  @override
  String get goToCall => 'காலுக்கு போ';

  @override
  String shareText(String link) {
    return 'வாக்குல என் வியாபாரத்துல சேருங்க: $link';
  }

  @override
  String get silentUntil => 'பேசி முடியும் வரை அமைதி';

  @override
  String get stOptIn => 'முதல்ல கேக்க ரெண்டு பேரும் சரி சொல்லுங்க';

  @override
  String get stListening => 'கேட்டுட்டு இருக்கேன்';

  @override
  String get stProposed => 'வியாபாரத்தை பாக்குறேன்';

  @override
  String get stChecked => 'வியாபாரம் சரி. இப்ப படிச்சு சொல்றேன்.';

  @override
  String get stNeedsApproval => 'முதலாளி சரி சொல்லணும்';

  @override
  String get stApproved => 'முதலாளி சரி சொன்னார்';

  @override
  String get stRejected =>
      'முதலாளி வேண்டாம்னார். மாத்துங்க, இல்லனா நிறுத்துங்க.';

  @override
  String get stReadBack => 'வியாபாரத்தை கேளுங்க';

  @override
  String get stConfirming => 'சரின்னா ஆமா சொல்லுங்க';

  @override
  String get stCommitted => 'ரெண்டு கணக்குலயும் எழுதியாச்சு';

  @override
  String get stReversed => 'ரெண்டு கணக்குலயும் ரத்து ஆச்சு';

  @override
  String get stAbandoned => 'நிறுத்தியாச்சு. எதுவும் எழுதல.';

  @override
  String get agentTalking => 'வாக்கு பேசுது';

  @override
  String get item => 'பொருள்';

  @override
  String get quantity => 'எவ்வளவு';

  @override
  String get rate => 'விலை';

  @override
  String get total => 'மொத்தம்';

  @override
  String get due => 'பணம் எப்ப';

  @override
  String get today => 'இன்னைக்கு';

  @override
  String get tomorrow => 'நாளைக்கு';

  @override
  String inDays(int n) {
    return '$n நாள்ல';
  }

  @override
  String get notSure => 'உறுதி இல்ல';

  @override
  String get notYet => 'இன்னும் சொல்லல';

  @override
  String perUnit(String unit) {
    return 'ஒரு $unit';
  }

  @override
  String get seller => 'விக்கிறவர்';

  @override
  String get buyer => 'வாங்குறவர்';

  @override
  String get you => 'நீங்க';

  @override
  String get saidYes => 'ஆமா சொன்னார்';

  @override
  String get waitingYes => 'காத்திருக்கு';

  @override
  String sayYes(String word) {
    return '“$word” சொல்லுங்க';
  }

  @override
  String tapInstead(String name) {
    return '$name சொன்னது கேக்கல. இங்க அழுத்துங்க.';
  }

  @override
  String get yes => 'ஆமா';

  @override
  String get no => 'இல்ல';

  @override
  String get changeSomething => 'ஏதாவது மாத்தணும்';

  @override
  String get end => 'முடி';

  @override
  String get endAsk => 'இப்ப நிறுத்தவா? இன்னும் எதுவும் எழுதல.';

  @override
  String get keepGoing => 'தொடரட்டும்';

  @override
  String get done => 'முடிஞ்சது';

  @override
  String get receipt => 'ரசீது';

  @override
  String get reconnecting => 'லைன் போச்சு. மறுபடி சேருது…';

  @override
  String get connecting => 'சேருது…';

  @override
  String get refused => 'இந்த வியாபாரத்துல சேர முடியாது. புது கோடு கேளுங்க.';

  @override
  String get micDenied =>
      'வாக்குக்கு மைக் வேணும். செட்டிங்ஸ்ல அனுமதிச்சு மறுபடி பண்ணுங்க.';

  @override
  String get micFailed => 'மைக் ஆரம்பிக்கல.';

  @override
  String get speaker => 'ஸ்பீக்கர்';

  @override
  String hears(String name, String language) {
    return '$name கேக்குறது $language';
  }

  @override
  String bothLanguages(String a, String b) {
    return '$a, $b புரியும்';
  }

  @override
  String get captionEmpty => 'அவங்க பேசுறது உங்க மொழியில இங்க வரும்.';

  @override
  String get dealToConfirm => 'வியாபாரம்';

  @override
  String get guestTitle => 'உங்களை வியாபாரத்துக்கு கூப்பிட்டிருக்காங்க';

  @override
  String get aiNotice =>
      'இந்த காலை ஒரு AI கேக்குது. பேச்சை உங்க மொழிக்கு மாத்தும், வியாபாரத்தை படிச்சு சொல்லும், ரெண்டு பேரும் ஆமா சொன்னா மட்டும் எழுதும். நீங்க ஆமா சொல்ற குரல் ஆதாரமா வெச்சிருக்கும்.';

  @override
  String get allowMic => 'மைக் அனுமதிச்சு சேரு';

  @override
  String get badLink => 'இந்த லிங்க் இனி வேலை செய்யாது. புதுசு கேளுங்க.';

  @override
  String get badJoinCode =>
      'இந்த கோடுல வியாபாரம் இல்ல. பார்த்து மறுபடி போடுங்க.';

  @override
  String overLimit(String party, String amount, String limit) {
    return '$party கடன் $amount ஆகும், எல்லை $limit';
  }

  @override
  String sellTo(String quantity, String item, String total) {
    return '$quantity $item, $total-க்கு';
  }

  @override
  String get approve => 'சரி';

  @override
  String get reject => 'வேண்டாம்';

  @override
  String get statusPending => 'உங்களுக்காக காத்திருக்கு';

  @override
  String get statusApproved => 'சரி சொல்லியாச்சு';

  @override
  String get statusRejected => 'வேண்டாம்னாச்சு';

  @override
  String get statusTimeout => 'நேரம் முடிஞ்சது';

  @override
  String get noApprovals => 'அனுமதிக்க எதுவும் இல்ல';

  @override
  String get responseTime => 'பதில் நேரம்';

  @override
  String get liveActions => 'வாக்கு என்ன பண்ணுது';

  @override
  String get noActions => 'இப்ப வியாபாரம் இல்ல. நடக்கும்போது இங்க வரும்.';

  @override
  String get actRunning => 'நடக்குது';

  @override
  String get actOk => 'முடிஞ்சது';

  @override
  String get actRefused => 'மறுத்தது';

  @override
  String get actError => 'தோல்வி';

  @override
  String get askLedger => 'கணக்கை கேளு';

  @override
  String get askHint => 'ரவி எவ்வளவு தரணும்?';

  @override
  String get ask => 'கேளு';

  @override
  String get confirmations => 'யார் ஆமா சொன்னாங்க';

  @override
  String get playClip => 'கேளு';

  @override
  String get stopClip => 'நிறுத்து';

  @override
  String get noClip => 'குரல் இல்ல';

  @override
  String get byTap => 'திரையில அழுத்தினார்';

  @override
  String get byVoice => 'வாயால சொன்னார்';

  @override
  String get yourBook => 'உங்க கணக்குல';

  @override
  String get debit => 'பற்று';

  @override
  String get credit => 'வரவு';

  @override
  String get undo => 'வியாபாரத்தை ரத்து பண்ணு';

  @override
  String get undoAsk => 'ரெண்டு கணக்குலயும் ரத்து ஆகும். ஏன்?';

  @override
  String get undoReason => 'காரணம்';

  @override
  String get undoYes => 'ஆமா, ரத்து பண்ணு';

  @override
  String get undoNo => 'வியாபாரம் இருக்கட்டும்';

  @override
  String get open => 'திற';

  @override
  String get unitKg => 'கிலோ';

  @override
  String get unitGram => 'கிராம்';

  @override
  String get unitQuintal => 'குவிண்டால்';

  @override
  String get unitTonne => 'டன்';

  @override
  String get unitMann => 'மணங்கு';

  @override
  String get unitPiece => 'எண்ணம்';

  @override
  String get unitDozen => 'டஜன்';

  @override
  String get unitLitre => 'லிட்டர்';

  @override
  String get unitBox => 'பெட்டி';

  @override
  String get unitBag => 'மூட்டை';

  @override
  String youHear(String language) {
    return 'நீங்க கேக்குறது $language';
  }
}
