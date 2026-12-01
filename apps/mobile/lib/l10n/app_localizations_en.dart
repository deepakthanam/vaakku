// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'Vaakku';

  @override
  String get tagline => 'Say it. Both agree. It\'s written.';

  @override
  String get pickLanguage => 'Your language';

  @override
  String get phoneNumber => 'Phone number';

  @override
  String get sendCode => 'Send code';

  @override
  String enterCode(String phone) {
    return 'Enter the code sent to $phone';
  }

  @override
  String get smsCode => '6-digit code';

  @override
  String get signIn => 'Sign in';

  @override
  String get changeNumber => 'Change number';

  @override
  String get signOut => 'Sign out';

  @override
  String get badPhone => 'Enter a 10-digit mobile number';

  @override
  String get badCode =>
      'That code is wrong or too old. Check it or send a new one.';

  @override
  String get tooMany => 'Too many tries. Wait a while and try again.';

  @override
  String get offline =>
      'Can\'t reach Vaakku. Check your internet and try again.';

  @override
  String failed(String reason) {
    return 'That didn\'t work: $reason';
  }

  @override
  String get tryAgain => 'Try again';

  @override
  String get counterMode => 'Counter deal';

  @override
  String get counterModeHint => 'Both of you at this phone';

  @override
  String get callMode => 'Call deal';

  @override
  String get callModeHint => 'They join from their own phone';

  @override
  String get joinWithCode => 'Join with a code';

  @override
  String get joinCode => 'Join code';

  @override
  String get join => 'Join';

  @override
  String get recentDeals => 'Recent deals';

  @override
  String get noDeals => 'No deals yet. Start one and it will show here.';

  @override
  String get ownerView => 'Owner view';

  @override
  String get noBusiness =>
      'This number is not linked to a shop yet. You can still join a deal with a code.';

  @override
  String get whoIsBuying => 'Who is buying?';

  @override
  String get newBuyer => 'Someone new';

  @override
  String get buyerName => 'Buyer\'s name';

  @override
  String get buyerPhone => 'Buyer\'s phone';

  @override
  String get needName => 'Enter the buyer\'s name';

  @override
  String get youSpeak => 'You speak';

  @override
  String get theySpeak => 'They speak';

  @override
  String get startDeal => 'Start the deal';

  @override
  String get startCall => 'Start the call';

  @override
  String get shareCode => 'Tell them this code, or send the link';

  @override
  String get shareLink => 'Send the link';

  @override
  String get goToCall => 'Go to the call';

  @override
  String shareText(String link) {
    return 'Join my deal on Vaakku: $link';
  }

  @override
  String get silentUntil => 'Silent until the terms settle';

  @override
  String get stOptIn => 'First, both say yes to listening';

  @override
  String get stListening => 'Listening';

  @override
  String get stProposed => 'Checking the deal';

  @override
  String get stChecked => 'Deal is fine. About to read it back.';

  @override
  String get stNeedsApproval => 'Waiting for the owner';

  @override
  String get stApproved => 'Owner said yes';

  @override
  String get stRejected => 'Owner said no. Change the deal or stop.';

  @override
  String get stReadBack => 'Listen to the deal';

  @override
  String get stConfirming => 'Say yes if it is right';

  @override
  String get stCommitted => 'Written in both books';

  @override
  String get stReversed => 'Deal undone in both books';

  @override
  String get stAbandoned => 'Stopped. Nothing was written.';

  @override
  String get agentTalking => 'Vaakku is speaking';

  @override
  String get item => 'Item';

  @override
  String get quantity => 'Quantity';

  @override
  String get rate => 'Rate';

  @override
  String get total => 'Total';

  @override
  String get due => 'Pay by';

  @override
  String get today => 'Today';

  @override
  String get tomorrow => 'Tomorrow';

  @override
  String inDays(int n) {
    return 'in $n days';
  }

  @override
  String get notSure => 'Not sure';

  @override
  String get notYet => 'Not said yet';

  @override
  String perUnit(String unit) {
    return 'per $unit';
  }

  @override
  String get seller => 'Seller';

  @override
  String get buyer => 'Buyer';

  @override
  String get you => 'You';

  @override
  String get saidYes => 'Said yes';

  @override
  String get waitingYes => 'Waiting';

  @override
  String sayYes(String word) {
    return 'Say “$word”';
  }

  @override
  String tapInstead(String name) {
    return 'Couldn\'t hear $name. Tap instead.';
  }

  @override
  String get yes => 'Yes';

  @override
  String get no => 'No';

  @override
  String get changeSomething => 'Change something';

  @override
  String get end => 'End';

  @override
  String get endAsk => 'Stop now? Nothing is written yet.';

  @override
  String get keepGoing => 'Keep going';

  @override
  String get done => 'Done';

  @override
  String get receipt => 'Receipt';

  @override
  String get reconnecting => 'Line dropped. Joining again…';

  @override
  String get connecting => 'Joining…';

  @override
  String get refused => 'You can\'t join this deal. Ask for a new code.';

  @override
  String get micDenied =>
      'Vaakku needs the microphone. Allow it in settings, then try again.';

  @override
  String get micFailed => 'The microphone did not start.';

  @override
  String get speaker => 'Loudspeaker';

  @override
  String hears(String name, String language) {
    return '$name hears $language';
  }

  @override
  String bothLanguages(String a, String b) {
    return 'Understands $a and $b';
  }

  @override
  String get captionEmpty => 'What they say shows here in your language.';

  @override
  String get dealToConfirm => 'The deal';

  @override
  String get guestTitle => 'You\'re invited to a deal';

  @override
  String get aiNotice =>
      'An AI listens to this call. It changes the talk into your language, reads the deal back and writes it down only if you both say yes. Your voice saying yes is kept as proof.';

  @override
  String get allowMic => 'Allow microphone and join';

  @override
  String get badLink => 'This link is no longer good. Ask for a new one.';

  @override
  String get badJoinCode => 'No deal with that code. Check it and try again.';

  @override
  String overLimit(String party, String amount, String limit) {
    return '$party would reach $amount against a $limit limit';
  }

  @override
  String sellTo(String quantity, String item, String total) {
    return '$quantity $item for $total';
  }

  @override
  String get approve => 'Approve';

  @override
  String get reject => 'Reject';

  @override
  String get statusPending => 'Waiting for you';

  @override
  String get statusApproved => 'Approved';

  @override
  String get statusRejected => 'Rejected';

  @override
  String get statusTimeout => 'Too late to answer';

  @override
  String get noApprovals => 'Nothing to approve';

  @override
  String get responseTime => 'Voice response time';

  @override
  String get liveActions => 'What Vaakku is doing';

  @override
  String get noActions => 'No deal running. Steps show here as they happen.';

  @override
  String get actRunning => 'Running';

  @override
  String get actOk => 'Done';

  @override
  String get actRefused => 'Refused';

  @override
  String get actError => 'Failed';

  @override
  String get askLedger => 'Ask your books';

  @override
  String get askHint => 'How much does Ravi owe me?';

  @override
  String get ask => 'Ask';

  @override
  String get confirmations => 'Who said yes';

  @override
  String get playClip => 'Play';

  @override
  String get stopClip => 'Stop';

  @override
  String get noClip => 'No recording';

  @override
  String get byTap => 'Tapped on screen';

  @override
  String get byVoice => 'Said aloud';

  @override
  String get yourBook => 'In your books';

  @override
  String get debit => 'Debit';

  @override
  String get credit => 'Credit';

  @override
  String get undo => 'Undo this deal';

  @override
  String get undoAsk => 'This cancels the deal in both books. Why?';

  @override
  String get undoReason => 'Reason';

  @override
  String get undoYes => 'Yes, undo it';

  @override
  String get undoNo => 'Keep the deal';

  @override
  String get open => 'Open';

  @override
  String get unitKg => 'kg';

  @override
  String get unitGram => 'gram';

  @override
  String get unitQuintal => 'quintal';

  @override
  String get unitTonne => 'tonne';

  @override
  String get unitMann => 'mann';

  @override
  String get unitPiece => 'piece';

  @override
  String get unitDozen => 'dozen';

  @override
  String get unitLitre => 'litre';

  @override
  String get unitBox => 'box';

  @override
  String get unitBag => 'bag';

  @override
  String youHear(String language) {
    return 'You hear $language';
  }
}
