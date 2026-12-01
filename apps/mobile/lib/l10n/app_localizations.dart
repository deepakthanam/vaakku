import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_hi.dart';
import 'app_localizations_ml.dart';
import 'app_localizations_ta.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('hi'),
    Locale('ml'),
    Locale('ta'),
  ];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'Vaakku'**
  String get appName;

  /// No description provided for @tagline.
  ///
  /// In en, this message translates to:
  /// **'Say it. Both agree. It\'s written.'**
  String get tagline;

  /// No description provided for @pickLanguage.
  ///
  /// In en, this message translates to:
  /// **'Your language'**
  String get pickLanguage;

  /// No description provided for @phoneNumber.
  ///
  /// In en, this message translates to:
  /// **'Phone number'**
  String get phoneNumber;

  /// No description provided for @sendCode.
  ///
  /// In en, this message translates to:
  /// **'Send code'**
  String get sendCode;

  /// No description provided for @enterCode.
  ///
  /// In en, this message translates to:
  /// **'Enter the code sent to {phone}'**
  String enterCode(String phone);

  /// No description provided for @smsCode.
  ///
  /// In en, this message translates to:
  /// **'6-digit code'**
  String get smsCode;

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signIn;

  /// No description provided for @changeNumber.
  ///
  /// In en, this message translates to:
  /// **'Change number'**
  String get changeNumber;

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// No description provided for @badPhone.
  ///
  /// In en, this message translates to:
  /// **'Enter a 10-digit mobile number'**
  String get badPhone;

  /// No description provided for @badCode.
  ///
  /// In en, this message translates to:
  /// **'That code is wrong or too old. Check it or send a new one.'**
  String get badCode;

  /// No description provided for @tooMany.
  ///
  /// In en, this message translates to:
  /// **'Too many tries. Wait a while and try again.'**
  String get tooMany;

  /// No description provided for @offline.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach Vaakku. Check your internet and try again.'**
  String get offline;

  /// No description provided for @failed.
  ///
  /// In en, this message translates to:
  /// **'That didn\'t work: {reason}'**
  String failed(String reason);

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// No description provided for @counterMode.
  ///
  /// In en, this message translates to:
  /// **'Counter deal'**
  String get counterMode;

  /// No description provided for @counterModeHint.
  ///
  /// In en, this message translates to:
  /// **'Both of you at this phone'**
  String get counterModeHint;

  /// No description provided for @callMode.
  ///
  /// In en, this message translates to:
  /// **'Call deal'**
  String get callMode;

  /// No description provided for @callModeHint.
  ///
  /// In en, this message translates to:
  /// **'They join from their own phone'**
  String get callModeHint;

  /// No description provided for @joinWithCode.
  ///
  /// In en, this message translates to:
  /// **'Join with a code'**
  String get joinWithCode;

  /// No description provided for @joinCode.
  ///
  /// In en, this message translates to:
  /// **'Join code'**
  String get joinCode;

  /// No description provided for @join.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get join;

  /// No description provided for @recentDeals.
  ///
  /// In en, this message translates to:
  /// **'Recent deals'**
  String get recentDeals;

  /// No description provided for @noDeals.
  ///
  /// In en, this message translates to:
  /// **'No deals yet. Start one and it will show here.'**
  String get noDeals;

  /// No description provided for @ownerView.
  ///
  /// In en, this message translates to:
  /// **'Owner view'**
  String get ownerView;

  /// No description provided for @noBusiness.
  ///
  /// In en, this message translates to:
  /// **'This number is not linked to a shop yet. You can still join a deal with a code.'**
  String get noBusiness;

  /// No description provided for @whoIsBuying.
  ///
  /// In en, this message translates to:
  /// **'Who is buying?'**
  String get whoIsBuying;

  /// No description provided for @newBuyer.
  ///
  /// In en, this message translates to:
  /// **'Someone new'**
  String get newBuyer;

  /// No description provided for @buyerName.
  ///
  /// In en, this message translates to:
  /// **'Buyer\'s name'**
  String get buyerName;

  /// No description provided for @buyerPhone.
  ///
  /// In en, this message translates to:
  /// **'Buyer\'s phone'**
  String get buyerPhone;

  /// No description provided for @needName.
  ///
  /// In en, this message translates to:
  /// **'Enter the buyer\'s name'**
  String get needName;

  /// No description provided for @youSpeak.
  ///
  /// In en, this message translates to:
  /// **'You speak'**
  String get youSpeak;

  /// No description provided for @theySpeak.
  ///
  /// In en, this message translates to:
  /// **'They speak'**
  String get theySpeak;

  /// No description provided for @startDeal.
  ///
  /// In en, this message translates to:
  /// **'Start the deal'**
  String get startDeal;

  /// No description provided for @startCall.
  ///
  /// In en, this message translates to:
  /// **'Start the call'**
  String get startCall;

  /// No description provided for @shareCode.
  ///
  /// In en, this message translates to:
  /// **'Tell them this code, or send the link'**
  String get shareCode;

  /// No description provided for @shareLink.
  ///
  /// In en, this message translates to:
  /// **'Send the link'**
  String get shareLink;

  /// No description provided for @goToCall.
  ///
  /// In en, this message translates to:
  /// **'Go to the call'**
  String get goToCall;

  /// No description provided for @shareText.
  ///
  /// In en, this message translates to:
  /// **'Join my deal on Vaakku: {link}'**
  String shareText(String link);

  /// No description provided for @silentUntil.
  ///
  /// In en, this message translates to:
  /// **'Silent until the terms settle'**
  String get silentUntil;

  /// No description provided for @stOptIn.
  ///
  /// In en, this message translates to:
  /// **'First, both say yes to listening'**
  String get stOptIn;

  /// No description provided for @stListening.
  ///
  /// In en, this message translates to:
  /// **'Listening'**
  String get stListening;

  /// No description provided for @stProposed.
  ///
  /// In en, this message translates to:
  /// **'Checking the deal'**
  String get stProposed;

  /// No description provided for @stChecked.
  ///
  /// In en, this message translates to:
  /// **'Deal is fine. About to read it back.'**
  String get stChecked;

  /// No description provided for @stNeedsApproval.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the owner'**
  String get stNeedsApproval;

  /// No description provided for @stApproved.
  ///
  /// In en, this message translates to:
  /// **'Owner said yes'**
  String get stApproved;

  /// No description provided for @stRejected.
  ///
  /// In en, this message translates to:
  /// **'Owner said no. Change the deal or stop.'**
  String get stRejected;

  /// No description provided for @stReadBack.
  ///
  /// In en, this message translates to:
  /// **'Listen to the deal'**
  String get stReadBack;

  /// No description provided for @stConfirming.
  ///
  /// In en, this message translates to:
  /// **'Say yes if it is right'**
  String get stConfirming;

  /// No description provided for @stCommitted.
  ///
  /// In en, this message translates to:
  /// **'Written in both books'**
  String get stCommitted;

  /// No description provided for @stReversed.
  ///
  /// In en, this message translates to:
  /// **'Deal undone in both books'**
  String get stReversed;

  /// No description provided for @stAbandoned.
  ///
  /// In en, this message translates to:
  /// **'Stopped. Nothing was written.'**
  String get stAbandoned;

  /// No description provided for @agentTalking.
  ///
  /// In en, this message translates to:
  /// **'Vaakku is speaking'**
  String get agentTalking;

  /// No description provided for @item.
  ///
  /// In en, this message translates to:
  /// **'Item'**
  String get item;

  /// No description provided for @quantity.
  ///
  /// In en, this message translates to:
  /// **'Quantity'**
  String get quantity;

  /// No description provided for @rate.
  ///
  /// In en, this message translates to:
  /// **'Rate'**
  String get rate;

  /// No description provided for @total.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get total;

  /// No description provided for @due.
  ///
  /// In en, this message translates to:
  /// **'Pay by'**
  String get due;

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @tomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get tomorrow;

  /// No description provided for @inDays.
  ///
  /// In en, this message translates to:
  /// **'in {n} days'**
  String inDays(int n);

  /// No description provided for @notSure.
  ///
  /// In en, this message translates to:
  /// **'Not sure'**
  String get notSure;

  /// No description provided for @notYet.
  ///
  /// In en, this message translates to:
  /// **'Not said yet'**
  String get notYet;

  /// No description provided for @perUnit.
  ///
  /// In en, this message translates to:
  /// **'per {unit}'**
  String perUnit(String unit);

  /// No description provided for @seller.
  ///
  /// In en, this message translates to:
  /// **'Seller'**
  String get seller;

  /// No description provided for @buyer.
  ///
  /// In en, this message translates to:
  /// **'Buyer'**
  String get buyer;

  /// No description provided for @you.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get you;

  /// No description provided for @saidYes.
  ///
  /// In en, this message translates to:
  /// **'Said yes'**
  String get saidYes;

  /// No description provided for @waitingYes.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get waitingYes;

  /// No description provided for @sayYes.
  ///
  /// In en, this message translates to:
  /// **'Say “{word}”'**
  String sayYes(String word);

  /// No description provided for @tapInstead.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t hear {name}. Tap instead.'**
  String tapInstead(String name);

  /// No description provided for @yes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get yes;

  /// No description provided for @no.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get no;

  /// No description provided for @changeSomething.
  ///
  /// In en, this message translates to:
  /// **'Change something'**
  String get changeSomething;

  /// No description provided for @end.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get end;

  /// No description provided for @endAsk.
  ///
  /// In en, this message translates to:
  /// **'Stop now? Nothing is written yet.'**
  String get endAsk;

  /// No description provided for @keepGoing.
  ///
  /// In en, this message translates to:
  /// **'Keep going'**
  String get keepGoing;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @receipt.
  ///
  /// In en, this message translates to:
  /// **'Receipt'**
  String get receipt;

  /// No description provided for @reconnecting.
  ///
  /// In en, this message translates to:
  /// **'Line dropped. Joining again…'**
  String get reconnecting;

  /// No description provided for @connecting.
  ///
  /// In en, this message translates to:
  /// **'Joining…'**
  String get connecting;

  /// No description provided for @refused.
  ///
  /// In en, this message translates to:
  /// **'You can\'t join this deal. Ask for a new code.'**
  String get refused;

  /// No description provided for @micDenied.
  ///
  /// In en, this message translates to:
  /// **'Vaakku needs the microphone. Allow it in settings, then try again.'**
  String get micDenied;

  /// No description provided for @micFailed.
  ///
  /// In en, this message translates to:
  /// **'The microphone did not start.'**
  String get micFailed;

  /// No description provided for @speaker.
  ///
  /// In en, this message translates to:
  /// **'Loudspeaker'**
  String get speaker;

  /// No description provided for @hears.
  ///
  /// In en, this message translates to:
  /// **'{name} hears {language}'**
  String hears(String name, String language);

  /// No description provided for @bothLanguages.
  ///
  /// In en, this message translates to:
  /// **'Understands {a} and {b}'**
  String bothLanguages(String a, String b);

  /// No description provided for @captionEmpty.
  ///
  /// In en, this message translates to:
  /// **'What they say shows here in your language.'**
  String get captionEmpty;

  /// No description provided for @dealToConfirm.
  ///
  /// In en, this message translates to:
  /// **'The deal'**
  String get dealToConfirm;

  /// No description provided for @guestTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re invited to a deal'**
  String get guestTitle;

  /// No description provided for @aiNotice.
  ///
  /// In en, this message translates to:
  /// **'An AI listens to this call. It changes the talk into your language, reads the deal back and writes it down only if you both say yes. Your voice saying yes is kept as proof.'**
  String get aiNotice;

  /// No description provided for @allowMic.
  ///
  /// In en, this message translates to:
  /// **'Allow microphone and join'**
  String get allowMic;

  /// No description provided for @badLink.
  ///
  /// In en, this message translates to:
  /// **'This link is no longer good. Ask for a new one.'**
  String get badLink;

  /// No description provided for @badJoinCode.
  ///
  /// In en, this message translates to:
  /// **'No deal with that code. Check it and try again.'**
  String get badJoinCode;

  /// No description provided for @overLimit.
  ///
  /// In en, this message translates to:
  /// **'{party} would reach {amount} against a {limit} limit'**
  String overLimit(String party, String amount, String limit);

  /// No description provided for @sellTo.
  ///
  /// In en, this message translates to:
  /// **'{quantity} {item} for {total}'**
  String sellTo(String quantity, String item, String total);

  /// No description provided for @approve.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get approve;

  /// No description provided for @reject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get reject;

  /// No description provided for @statusPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting for you'**
  String get statusPending;

  /// No description provided for @statusApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get statusApproved;

  /// No description provided for @statusRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get statusRejected;

  /// No description provided for @statusTimeout.
  ///
  /// In en, this message translates to:
  /// **'Too late to answer'**
  String get statusTimeout;

  /// No description provided for @noApprovals.
  ///
  /// In en, this message translates to:
  /// **'Nothing to approve'**
  String get noApprovals;

  /// No description provided for @responseTime.
  ///
  /// In en, this message translates to:
  /// **'Voice response time'**
  String get responseTime;

  /// No description provided for @liveActions.
  ///
  /// In en, this message translates to:
  /// **'What Vaakku is doing'**
  String get liveActions;

  /// No description provided for @noActions.
  ///
  /// In en, this message translates to:
  /// **'No deal running. Steps show here as they happen.'**
  String get noActions;

  /// No description provided for @actRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get actRunning;

  /// No description provided for @actOk.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get actOk;

  /// No description provided for @actRefused.
  ///
  /// In en, this message translates to:
  /// **'Refused'**
  String get actRefused;

  /// No description provided for @actError.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get actError;

  /// No description provided for @askLedger.
  ///
  /// In en, this message translates to:
  /// **'Ask your books'**
  String get askLedger;

  /// No description provided for @askHint.
  ///
  /// In en, this message translates to:
  /// **'How much does Ravi owe me?'**
  String get askHint;

  /// No description provided for @ask.
  ///
  /// In en, this message translates to:
  /// **'Ask'**
  String get ask;

  /// No description provided for @confirmations.
  ///
  /// In en, this message translates to:
  /// **'Who said yes'**
  String get confirmations;

  /// No description provided for @playClip.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get playClip;

  /// No description provided for @stopClip.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stopClip;

  /// No description provided for @noClip.
  ///
  /// In en, this message translates to:
  /// **'No recording'**
  String get noClip;

  /// No description provided for @byTap.
  ///
  /// In en, this message translates to:
  /// **'Tapped on screen'**
  String get byTap;

  /// No description provided for @byVoice.
  ///
  /// In en, this message translates to:
  /// **'Said aloud'**
  String get byVoice;

  /// No description provided for @yourBook.
  ///
  /// In en, this message translates to:
  /// **'In your books'**
  String get yourBook;

  /// No description provided for @debit.
  ///
  /// In en, this message translates to:
  /// **'Debit'**
  String get debit;

  /// No description provided for @credit.
  ///
  /// In en, this message translates to:
  /// **'Credit'**
  String get credit;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo this deal'**
  String get undo;

  /// No description provided for @undoAsk.
  ///
  /// In en, this message translates to:
  /// **'This cancels the deal in both books. Why?'**
  String get undoAsk;

  /// No description provided for @undoReason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get undoReason;

  /// No description provided for @undoYes.
  ///
  /// In en, this message translates to:
  /// **'Yes, undo it'**
  String get undoYes;

  /// No description provided for @undoNo.
  ///
  /// In en, this message translates to:
  /// **'Keep the deal'**
  String get undoNo;

  /// No description provided for @open.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get open;

  /// No description provided for @unitKg.
  ///
  /// In en, this message translates to:
  /// **'kg'**
  String get unitKg;

  /// No description provided for @unitGram.
  ///
  /// In en, this message translates to:
  /// **'gram'**
  String get unitGram;

  /// No description provided for @unitQuintal.
  ///
  /// In en, this message translates to:
  /// **'quintal'**
  String get unitQuintal;

  /// No description provided for @unitTonne.
  ///
  /// In en, this message translates to:
  /// **'tonne'**
  String get unitTonne;

  /// No description provided for @unitMann.
  ///
  /// In en, this message translates to:
  /// **'mann'**
  String get unitMann;

  /// No description provided for @unitPiece.
  ///
  /// In en, this message translates to:
  /// **'piece'**
  String get unitPiece;

  /// No description provided for @unitDozen.
  ///
  /// In en, this message translates to:
  /// **'dozen'**
  String get unitDozen;

  /// No description provided for @unitLitre.
  ///
  /// In en, this message translates to:
  /// **'litre'**
  String get unitLitre;

  /// No description provided for @unitBox.
  ///
  /// In en, this message translates to:
  /// **'box'**
  String get unitBox;

  /// No description provided for @unitBag.
  ///
  /// In en, this message translates to:
  /// **'bag'**
  String get unitBag;

  /// No description provided for @youHear.
  ///
  /// In en, this message translates to:
  /// **'You hear {language}'**
  String youHear(String language);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'hi', 'ml', 'ta'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'hi':
      return AppLocalizationsHi();
    case 'ml':
      return AppLocalizationsMl();
    case 'ta':
      return AppLocalizationsTa();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
