import 'package:material_ui/material_ui.dart';

import '../data/api.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';

extension Words on BuildContext {
  AppLocalizations get t => AppLocalizations.of(this);
  TextTheme get text => Theme.of(this).textTheme;
  String get lang => Localizations.localeOf(this).languageCode;
}

/// Languages are always shown in their own script.
const languageNames = {'ml': 'മലയാളം', 'hi': 'हिन्दी', 'ta': 'தமிழ்', 'en': 'English'};

String languageName(String code) => languageNames[langCode(code)]!;

/// What to say aloud for yes, in the language that side speaks.
const yesWords = {'ml': 'അതെ (athe)', 'hi': 'हाँ (haan)', 'ta': 'ஆமா (aamaa)', 'en': 'yes'};

String unitName(AppLocalizations t, String? unit) => switch (unit?.toLowerCase()) {
  null => '',
  'kg' => t.unitKg,
  'gram' || 'g' => t.unitGram,
  'quintal' => t.unitQuintal,
  'tonne' => t.unitTonne,
  'mann' => t.unitMann,
  'piece' => t.unitPiece,
  'dozen' => t.unitDozen,
  'litre' => t.unitLitre,
  'box' => t.unitBox,
  'sack' || 'bag' => t.unitBag,
  _ => unit!,
};

String stateText(AppLocalizations t, DealState s) => switch (s) {
  DealState.optIn => t.stOptIn,
  DealState.listening => t.stListening,
  DealState.proposed => t.stProposed,
  DealState.checked => t.stChecked,
  DealState.needsApproval => t.stNeedsApproval,
  DealState.approved => t.stApproved,
  DealState.rejected => t.stRejected,
  DealState.readBack => t.stReadBack,
  DealState.confirming => t.stConfirming,
  DealState.committed => t.stCommitted,
  DealState.reversed => t.stReversed,
  DealState.abandoned => t.stAbandoned,
};

String errorText(AppLocalizations t, Object e) {
  if (e is ApiError) {
    if (e.offline) return t.offline;
    return t.failed(e.message.isEmpty ? e.code : e.message);
  }
  return t.failed('$e');
}
