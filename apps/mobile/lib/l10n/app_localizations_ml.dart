// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Malayalam (`ml`).
class AppLocalizationsMl extends AppLocalizations {
  AppLocalizationsMl([String locale = 'ml']) : super(locale);

  @override
  String get appName => 'വാക്ക്';

  @override
  String get tagline => 'പറയൂ. രണ്ടുപേരും സമ്മതിക്കൂ. എഴുതിക്കഴിഞ്ഞു.';

  @override
  String get pickLanguage => 'നിങ്ങളുടെ ഭാഷ';

  @override
  String get phoneNumber => 'ഫോൺ നമ്പർ';

  @override
  String get sendCode => 'കോഡ് അയയ്ക്കൂ';

  @override
  String enterCode(String phone) {
    return '$phone-ൽ വന്ന കോഡ് ഇടൂ';
  }

  @override
  String get smsCode => '6 അക്ക കോഡ്';

  @override
  String get signIn => 'അകത്തേക്ക്';

  @override
  String get changeNumber => 'നമ്പർ മാറ്റൂ';

  @override
  String get signOut => 'പുറത്തുകടക്കൂ';

  @override
  String get badPhone => '10 അക്ക മൊബൈൽ നമ്പർ ഇടൂ';

  @override
  String get badCode =>
      'കോഡ് തെറ്റാണ്, അല്ലെങ്കിൽ പഴയതാണ്. നോക്കൂ, അല്ലെങ്കിൽ പുതിയത് വാങ്ങൂ.';

  @override
  String get tooMany => 'ഒരുപാട് തവണ ശ്രമിച്ചു. കുറച്ച് കഴിഞ്ഞ് നോക്കൂ.';

  @override
  String get offline =>
      'വാക്കിൽ എത്താൻ പറ്റുന്നില്ല. ഇന്റർനെറ്റ് നോക്കി വീണ്ടും ശ്രമിക്കൂ.';

  @override
  String failed(String reason) {
    return 'നടന്നില്ല: $reason';
  }

  @override
  String get tryAgain => 'വീണ്ടും ശ്രമിക്കൂ';

  @override
  String get counterMode => 'കടയിലെ കച്ചവടം';

  @override
  String get counterModeHint => 'രണ്ടുപേരും ഈ ഫോണിനടുത്ത്';

  @override
  String get callMode => 'ഫോണിലൂടെ കച്ചവടം';

  @override
  String get callModeHint => 'അവർ സ്വന്തം ഫോണിൽ നിന്ന്';

  @override
  String get joinWithCode => 'കോഡ് വെച്ച് ചേരൂ';

  @override
  String get joinCode => 'ചേരാനുള്ള കോഡ്';

  @override
  String get join => 'ചേരൂ';

  @override
  String get recentDeals => 'കഴിഞ്ഞ കച്ചവടങ്ങൾ';

  @override
  String get noDeals => 'ഇതുവരെ ഒന്നുമില്ല. തുടങ്ങൂ, ഇവിടെ കാണാം.';

  @override
  String get ownerView => 'ഉടമ';

  @override
  String get noBusiness =>
      'ഈ നമ്പർ ഒരു കടയുമായും ചേർത്തിട്ടില്ല. കോഡ് വെച്ച് കച്ചവടത്തിൽ ചേരാം.';

  @override
  String get whoIsBuying => 'ആരാണ് വാങ്ങുന്നത്?';

  @override
  String get newBuyer => 'പുതിയ ആൾ';

  @override
  String get buyerName => 'വാങ്ങുന്ന ആളുടെ പേര്';

  @override
  String get buyerPhone => 'വാങ്ങുന്ന ആളുടെ ഫോൺ';

  @override
  String get needName => 'വാങ്ങുന്ന ആളുടെ പേര് ഇടൂ';

  @override
  String get youSpeak => 'നിങ്ങൾ പറയുന്നത്';

  @override
  String get theySpeak => 'അവർ പറയുന്നത്';

  @override
  String get startDeal => 'കച്ചവടം തുടങ്ങൂ';

  @override
  String get startCall => 'കോൾ തുടങ്ങൂ';

  @override
  String get shareCode => 'ഈ കോഡ് പറയൂ, അല്ലെങ്കിൽ ലിങ്ക് അയയ്ക്കൂ';

  @override
  String get shareLink => 'ലിങ്ക് അയയ്ക്കൂ';

  @override
  String get goToCall => 'കോളിലേക്ക്';

  @override
  String shareText(String link) {
    return 'വാക്കിൽ എന്റെ കച്ചവടത്തിൽ ചേരൂ: $link';
  }

  @override
  String get silentUntil => 'ധാരണയാകും വരെ മിണ്ടില്ല';

  @override
  String get stOptIn => 'ആദ്യം കേൾക്കാൻ രണ്ടുപേരും സമ്മതം പറയൂ';

  @override
  String get stListening => 'കേൾക്കുന്നു';

  @override
  String get stProposed => 'കച്ചവടം നോക്കുന്നു';

  @override
  String get stChecked => 'കച്ചവടം ശരിയാണ്. ഇനി വായിച്ചുതരാം.';

  @override
  String get stNeedsApproval => 'ഉടമയുടെ സമ്മതം കാത്തിരിക്കുന്നു';

  @override
  String get stApproved => 'ഉടമ സമ്മതിച്ചു';

  @override
  String get stRejected => 'ഉടമ വേണ്ടെന്ന് പറഞ്ഞു. മാറ്റൂ, അല്ലെങ്കിൽ നിർത്തൂ.';

  @override
  String get stReadBack => 'കച്ചവടം കേൾക്കൂ';

  @override
  String get stConfirming => 'ശരിയെങ്കിൽ അതെ എന്ന് പറയൂ';

  @override
  String get stCommitted => 'രണ്ട് കണക്കിലും എഴുതി';

  @override
  String get stReversed => 'രണ്ട് കണക്കിലും തിരിച്ചെടുത്തു';

  @override
  String get stAbandoned => 'നിർത്തി. ഒന്നും എഴുതിയില്ല.';

  @override
  String get agentTalking => 'വാക്ക് സംസാരിക്കുന്നു';

  @override
  String get item => 'സാധനം';

  @override
  String get quantity => 'എത്ര';

  @override
  String get rate => 'വില';

  @override
  String get total => 'ആകെ';

  @override
  String get due => 'പണം എന്ന്';

  @override
  String get today => 'ഇന്ന്';

  @override
  String get tomorrow => 'നാളെ';

  @override
  String inDays(int n) {
    return '$n ദിവസത്തിൽ';
  }

  @override
  String get notSure => 'ഉറപ്പില്ല';

  @override
  String get notYet => 'പറഞ്ഞിട്ടില്ല';

  @override
  String perUnit(String unit) {
    return 'ഒരു $unit';
  }

  @override
  String get seller => 'വിൽക്കുന്ന ആൾ';

  @override
  String get buyer => 'വാങ്ങുന്ന ആൾ';

  @override
  String get you => 'നിങ്ങൾ';

  @override
  String get saidYes => 'അതെ എന്ന് പറഞ്ഞു';

  @override
  String get waitingYes => 'കാക്കുന്നു';

  @override
  String sayYes(String word) {
    return '“$word” എന്ന് പറയൂ';
  }

  @override
  String tapInstead(String name) {
    return '$name പറഞ്ഞത് കേട്ടില്ല. ഇവിടെ അമർത്തൂ.';
  }

  @override
  String get yes => 'അതെ';

  @override
  String get no => 'അല്ല';

  @override
  String get changeSomething => 'എന്തെങ്കിലും മാറ്റണം';

  @override
  String get end => 'നിർത്തൂ';

  @override
  String get endAsk => 'ഇപ്പോൾ നിർത്തണോ? ഒന്നും എഴുതിയിട്ടില്ല.';

  @override
  String get keepGoing => 'തുടരട്ടെ';

  @override
  String get done => 'കഴിഞ്ഞു';

  @override
  String get receipt => 'രസീത്';

  @override
  String get reconnecting => 'ലൈൻ പോയി. വീണ്ടും ചേരുന്നു…';

  @override
  String get connecting => 'ചേരുന്നു…';

  @override
  String get refused => 'ഈ കച്ചവടത്തിൽ ചേരാൻ പറ്റില്ല. പുതിയ കോഡ് ചോദിക്കൂ.';

  @override
  String get micDenied =>
      'വാക്കിന് മൈക്ക് വേണം. സെറ്റിംഗ്സിൽ അനുവദിച്ച് വീണ്ടും നോക്കൂ.';

  @override
  String get micFailed => 'മൈക്ക് തുടങ്ങിയില്ല.';

  @override
  String get speaker => 'സ്പീക്കർ';

  @override
  String hears(String name, String language) {
    return '$name കേൾക്കുന്നത് $language';
  }

  @override
  String bothLanguages(String a, String b) {
    return '$a, $b മനസ്സിലാകും';
  }

  @override
  String get captionEmpty => 'അവർ പറയുന്നത് നിങ്ങളുടെ ഭാഷയിൽ ഇവിടെ കാണാം.';

  @override
  String get dealToConfirm => 'കച്ചവടം';

  @override
  String get guestTitle => 'നിങ്ങളെ ഒരു കച്ചവടത്തിന് വിളിച്ചിരിക്കുന്നു';

  @override
  String get aiNotice =>
      'ഈ കോൾ ഒരു AI കേൾക്കുന്നുണ്ട്. സംസാരം നിങ്ങളുടെ ഭാഷയിലാക്കും, കച്ചവടം വായിച്ചുതരും, രണ്ടുപേരും അതെ എന്ന് പറഞ്ഞാൽ മാത്രം എഴുതും. നിങ്ങൾ അതെ എന്ന് പറയുന്ന ശബ്ദം തെളിവായി സൂക്ഷിക്കും.';

  @override
  String get allowMic => 'മൈക്ക് അനുവദിച്ച് ചേരൂ';

  @override
  String get badLink => 'ഈ ലിങ്ക് ഇനി പറ്റില്ല. പുതിയത് ചോദിക്കൂ.';

  @override
  String get badJoinCode => 'ഈ കോഡിൽ കച്ചവടമില്ല. നോക്കി വീണ്ടും ഇടൂ.';

  @override
  String overLimit(String party, String amount, String limit) {
    return '$party-ന്റെ കടം $amount ആകും, പരിധി $limit';
  }

  @override
  String sellTo(String quantity, String item, String total) {
    return '$quantity $item, $total-ന്';
  }

  @override
  String get approve => 'സമ്മതിക്കുന്നു';

  @override
  String get reject => 'വേണ്ട';

  @override
  String get statusPending => 'നിങ്ങളെ കാത്തിരിക്കുന്നു';

  @override
  String get statusApproved => 'സമ്മതിച്ചു';

  @override
  String get statusRejected => 'വേണ്ടെന്ന് പറഞ്ഞു';

  @override
  String get statusTimeout => 'സമയം കഴിഞ്ഞു';

  @override
  String get noApprovals => 'അനുമതിക്ക് ഒന്നുമില്ല';

  @override
  String get responseTime => 'മറുപടി സമയം';

  @override
  String get liveActions => 'വാക്ക് ചെയ്യുന്നത്';

  @override
  String get noActions => 'ഇപ്പോൾ കച്ചവടമില്ല. നടക്കുമ്പോൾ ഇവിടെ കാണാം.';

  @override
  String get actRunning => 'നടക്കുന്നു';

  @override
  String get actOk => 'കഴിഞ്ഞു';

  @override
  String get actRefused => 'തടഞ്ഞു';

  @override
  String get actError => 'പറ്റിയില്ല';

  @override
  String get askLedger => 'കണക്കിനോട് ചോദിക്കൂ';

  @override
  String get askHint => 'രവി എത്ര തരാനുണ്ട്?';

  @override
  String get ask => 'ചോദിക്കൂ';

  @override
  String get confirmations => 'ആരൊക്കെ സമ്മതിച്ചു';

  @override
  String get playClip => 'കേൾക്കൂ';

  @override
  String get stopClip => 'നിർത്തൂ';

  @override
  String get noClip => 'ശബ്ദമില്ല';

  @override
  String get byTap => 'സ്ക്രീനിൽ അമർത്തി';

  @override
  String get byVoice => 'വായ കൊണ്ട് പറഞ്ഞു';

  @override
  String get yourBook => 'നിങ്ങളുടെ കണക്കിൽ';

  @override
  String get debit => 'പറ്റ്';

  @override
  String get credit => 'വരവ്';

  @override
  String get undo => 'കച്ചവടം തിരിച്ചെടുക്കൂ';

  @override
  String get undoAsk => 'രണ്ട് കണക്കിലും കച്ചവടം റദ്ദാകും. എന്തുകൊണ്ട്?';

  @override
  String get undoReason => 'കാരണം';

  @override
  String get undoYes => 'അതെ, തിരിച്ചെടുക്കൂ';

  @override
  String get undoNo => 'കച്ചവടം ഇരിക്കട്ടെ';

  @override
  String get open => 'തുറക്കൂ';

  @override
  String get unitKg => 'കിലോ';

  @override
  String get unitGram => 'ഗ്രാം';

  @override
  String get unitQuintal => 'ക്വിന്റൽ';

  @override
  String get unitTonne => 'ടൺ';

  @override
  String get unitMann => 'മന്ന്';

  @override
  String get unitPiece => 'എണ്ണം';

  @override
  String get unitDozen => 'ഡസൻ';

  @override
  String get unitLitre => 'ലിറ്റർ';

  @override
  String get unitBox => 'പെട്ടി';

  @override
  String get unitBag => 'ചാക്ക്';

  @override
  String youHear(String language) {
    return 'നിങ്ങൾ കേൾക്കുന്നത് $language';
  }
}
