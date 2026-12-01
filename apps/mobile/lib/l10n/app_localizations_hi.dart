// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hindi (`hi`).
class AppLocalizationsHi extends AppLocalizations {
  AppLocalizationsHi([String locale = 'hi']) : super(locale);

  @override
  String get appName => 'वाक्कु';

  @override
  String get tagline => 'बोलो। दोनों हाँ कहें। लिख गया।';

  @override
  String get pickLanguage => 'आपकी भाषा';

  @override
  String get phoneNumber => 'फ़ोन नंबर';

  @override
  String get sendCode => 'कोड भेजो';

  @override
  String enterCode(String phone) {
    return '$phone पर आया कोड डालो';
  }

  @override
  String get smsCode => '6 अंकों का कोड';

  @override
  String get signIn => 'अंदर आओ';

  @override
  String get changeNumber => 'नंबर बदलो';

  @override
  String get signOut => 'बाहर निकलो';

  @override
  String get badPhone => '10 अंकों का मोबाइल नंबर डालो';

  @override
  String get badCode => 'कोड गलत है या पुराना हो गया। देखो या नया मँगाओ।';

  @override
  String get tooMany => 'बहुत बार कोशिश हो गई। थोड़ा रुककर करो।';

  @override
  String get offline => 'वाक्कु तक नहीं पहुँच रहे। इंटरनेट देखो और फिर करो।';

  @override
  String failed(String reason) {
    return 'नहीं हुआ: $reason';
  }

  @override
  String get tryAgain => 'फिर करो';

  @override
  String get counterMode => 'दुकान पर सौदा';

  @override
  String get counterModeHint => 'दोनों इसी फ़ोन पर';

  @override
  String get callMode => 'फ़ोन पर सौदा';

  @override
  String get callModeHint => 'वो अपने फ़ोन से जुड़ेंगे';

  @override
  String get joinWithCode => 'कोड से जुड़ो';

  @override
  String get joinCode => 'जुड़ने का कोड';

  @override
  String get join => 'जुड़ो';

  @override
  String get recentDeals => 'पिछले सौदे';

  @override
  String get noDeals => 'अभी कोई सौदा नहीं। शुरू करो, यहाँ दिखेगा।';

  @override
  String get ownerView => 'मालिक';

  @override
  String get noBusiness =>
      'यह नंबर अभी किसी दुकान से नहीं जुड़ा। कोड से सौदे में जुड़ सकते हो।';

  @override
  String get whoIsBuying => 'कौन ले रहा है?';

  @override
  String get newBuyer => 'कोई नया';

  @override
  String get buyerName => 'लेने वाले का नाम';

  @override
  String get buyerPhone => 'लेने वाले का फ़ोन';

  @override
  String get needName => 'लेने वाले का नाम डालो';

  @override
  String get youSpeak => 'आप बोलते हो';

  @override
  String get theySpeak => 'वो बोलते हैं';

  @override
  String get startDeal => 'सौदा शुरू करो';

  @override
  String get startCall => 'फ़ोन शुरू करो';

  @override
  String get shareCode => 'यह कोड बता दो, या लिंक भेजो';

  @override
  String get shareLink => 'लिंक भेजो';

  @override
  String get goToCall => 'फ़ोन पर जाओ';

  @override
  String shareText(String link) {
    return 'वाक्कु पर मेरे सौदे में जुड़ो: $link';
  }

  @override
  String get silentUntil => 'बात पक्की होने तक चुप';

  @override
  String get stOptIn => 'पहले दोनों सुनने की हाँ कहें';

  @override
  String get stListening => 'सुन रहा हूँ';

  @override
  String get stProposed => 'सौदा देख रहा हूँ';

  @override
  String get stChecked => 'सौदा ठीक है। अब पढ़कर सुनाऊँगा।';

  @override
  String get stNeedsApproval => 'मालिक की हाँ का इंतज़ार';

  @override
  String get stApproved => 'मालिक ने हाँ कहा';

  @override
  String get stRejected => 'मालिक ने मना किया। सौदा बदलो या रोको।';

  @override
  String get stReadBack => 'सौदा सुनो';

  @override
  String get stConfirming => 'सही है तो हाँ कहो';

  @override
  String get stCommitted => 'दोनों बही में लिख गया';

  @override
  String get stReversed => 'दोनों बही से सौदा वापस';

  @override
  String get stAbandoned => 'रुक गया। कुछ नहीं लिखा।';

  @override
  String get agentTalking => 'वाक्कु बोल रहा है';

  @override
  String get item => 'माल';

  @override
  String get quantity => 'कितना';

  @override
  String get rate => 'भाव';

  @override
  String get total => 'कुल';

  @override
  String get due => 'पैसा कब';

  @override
  String get today => 'आज';

  @override
  String get tomorrow => 'कल';

  @override
  String inDays(int n) {
    return '$n दिन में';
  }

  @override
  String get notSure => 'पक्का नहीं';

  @override
  String get notYet => 'अभी नहीं बोला';

  @override
  String perUnit(String unit) {
    return 'प्रति $unit';
  }

  @override
  String get seller => 'बेचने वाला';

  @override
  String get buyer => 'लेने वाला';

  @override
  String get you => 'आप';

  @override
  String get saidYes => 'हाँ कहा';

  @override
  String get waitingYes => 'इंतज़ार';

  @override
  String sayYes(String word) {
    return '“$word” बोलो';
  }

  @override
  String tapInstead(String name) {
    return '$name की आवाज़ नहीं मिली। यहाँ दबाओ।';
  }

  @override
  String get yes => 'हाँ';

  @override
  String get no => 'नहीं';

  @override
  String get changeSomething => 'कुछ बदलना है';

  @override
  String get end => 'बंद करो';

  @override
  String get endAsk => 'अभी रोकें? अभी कुछ नहीं लिखा।';

  @override
  String get keepGoing => 'चलने दो';

  @override
  String get done => 'हो गया';

  @override
  String get receipt => 'रसीद';

  @override
  String get reconnecting => 'लाइन कट गई। फिर जुड़ रहे हैं…';

  @override
  String get connecting => 'जुड़ रहे हैं…';

  @override
  String get refused => 'इस सौदे में नहीं जुड़ सकते। नया कोड माँगो।';

  @override
  String get micDenied => 'वाक्कु को माइक चाहिए। सेटिंग में चालू करो, फिर करो।';

  @override
  String get micFailed => 'माइक चालू नहीं हुआ।';

  @override
  String get speaker => 'स्पीकर';

  @override
  String hears(String name, String language) {
    return '$name को $language सुनाई देगी';
  }

  @override
  String bothLanguages(String a, String b) {
    return '$a और $b समझता है';
  }

  @override
  String get captionEmpty => 'वो जो बोलेंगे, यहाँ आपकी भाषा में दिखेगा।';

  @override
  String get dealToConfirm => 'सौदा';

  @override
  String get guestTitle => 'आपको सौदे में बुलाया है';

  @override
  String get aiNotice =>
      'इस कॉल को एक AI सुनता है। बात को आपकी भाषा में बदलता है, सौदा पढ़कर सुनाता है, और दोनों हाँ कहें तभी लिखता है। आपकी “हाँ” की आवाज़ सबूत के लिए रखी जाती है।';

  @override
  String get allowMic => 'माइक चालू करो और जुड़ो';

  @override
  String get badLink => 'यह लिंक अब नहीं चलता। नया माँगो।';

  @override
  String get badJoinCode => 'इस कोड का कोई सौदा नहीं। देखकर फिर डालो।';

  @override
  String overLimit(String party, String amount, String limit) {
    return '$party का उधार $amount हो जाएगा, हद $limit है';
  }

  @override
  String sellTo(String quantity, String item, String total) {
    return '$quantity $item, $total में';
  }

  @override
  String get approve => 'मंज़ूर';

  @override
  String get reject => 'मना';

  @override
  String get statusPending => 'आपका इंतज़ार';

  @override
  String get statusApproved => 'मंज़ूर हुआ';

  @override
  String get statusRejected => 'मना किया';

  @override
  String get statusTimeout => 'समय निकल गया';

  @override
  String get noApprovals => 'मंज़ूरी के लिए कुछ नहीं';

  @override
  String get responseTime => 'जवाब का समय';

  @override
  String get liveActions => 'वाक्कु क्या कर रहा है';

  @override
  String get noActions => 'अभी कोई सौदा नहीं चल रहा। काम यहाँ दिखेगा।';

  @override
  String get actRunning => 'चल रहा';

  @override
  String get actOk => 'हुआ';

  @override
  String get actRefused => 'रोका';

  @override
  String get actError => 'नहीं हुआ';

  @override
  String get askLedger => 'बही से पूछो';

  @override
  String get askHint => 'रवि पर कितना बाकी है?';

  @override
  String get ask => 'पूछो';

  @override
  String get confirmations => 'किसने हाँ कहा';

  @override
  String get playClip => 'सुनो';

  @override
  String get stopClip => 'रोको';

  @override
  String get noClip => 'आवाज़ नहीं है';

  @override
  String get byTap => 'स्क्रीन पर दबाया';

  @override
  String get byVoice => 'बोलकर कहा';

  @override
  String get yourBook => 'आपकी बही में';

  @override
  String get debit => 'नाम';

  @override
  String get credit => 'जमा';

  @override
  String get undo => 'सौदा वापस लो';

  @override
  String get undoAsk => 'दोनों बही से सौदा हट जाएगा। क्यों?';

  @override
  String get undoReason => 'वजह';

  @override
  String get undoYes => 'हाँ, वापस लो';

  @override
  String get undoNo => 'सौदा रहने दो';

  @override
  String get open => 'खोलो';

  @override
  String get unitKg => 'किलो';

  @override
  String get unitGram => 'ग्राम';

  @override
  String get unitQuintal => 'क्विंटल';

  @override
  String get unitTonne => 'टन';

  @override
  String get unitMann => 'मन';

  @override
  String get unitPiece => 'नग';

  @override
  String get unitDozen => 'दर्जन';

  @override
  String get unitLitre => 'लीटर';

  @override
  String get unitBox => 'पेटी';

  @override
  String get unitBag => 'बोरी';

  @override
  String youHear(String language) {
    return 'आपको $language सुनाई देगी';
  }
}
