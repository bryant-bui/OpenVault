import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/widgets/tour_coachmark_overlay.dart';
import '../../l10n/app_localizations.dart';

/// Stitch Tour 1–9 (134–142) + Vault+ Tour 1–4 (143–146), verbatim VI copy.
/// EN is a translation of the same steps. The Vault+ step 1 Stitch text says
/// "đổi mã PIN"; design-system.md forbids legacy PIN terminology for Vault+,
/// so it reads "đổi mật khẩu chính" here.
class OpenVaultTourSpecs {
  static List<TourStepSpec> mobileTour(AppLocalizations l10n) => [
    TourStepSpec(
      id: 'context-filters',
      icon: Symbols.tune,
      alignment: Alignment.topCenter,
      title: l10n.tourContextFilters,
      description: l10n.tourQuicklyFilterAccountsByWorkPersonalFinanceOr,
    ),
    TourStepSpec(
      id: 'security-score-watchtower',
      icon: Symbols.radar,
      alignment: Alignment.topCenter,
      title: l10n.tourSafetyScoreWatchtower,
      description: l10n.tourTapToCheckWeakOrReusedPasswordsAnd,
    ),
    TourStepSpec(
      id: 'search-swipe-right',
      icon: Symbols.swipe_right,
      alignment: Alignment.center,
      title: l10n.tourSearchSwipeRight,
      description: l10n.tourSwipeRightOrTapTheSearchBarTo,
    ),
    TourStepSpec(
      id: 'favorites-2fa',
      icon: Symbols.star,
      alignment: Alignment.center,
      title: l10n.tourFavorites1Tap2FA,
      description: l10n.tourQuicklyCopyPinnedAccountsAnd2FACodesRight,
    ),
    TourStepSpec(
      id: 'items-vault-plus',
      icon: Symbols.shield_lock,
      alignment: Alignment.bottomCenter,
      title: l10n.tourItemsVaultVaultSafe,
      description: l10n.tourSwitchQuicklyBetweenTheRegularItemVaultAnd,
    ),
    TourStepSpec(
      id: 'quick-menu',
      icon: Symbols.touch_app,
      alignment: Alignment.bottomRight,
      title: l10n.tourTapOrHoldForQuickMenu,
      description: l10n.tourTapToAddANewItemHoldFor,
    ),
    TourStepSpec(
      id: 'account-autofill-swipe-left',
      icon: Symbols.swipe_left,
      alignment: Alignment.center,
      title: l10n.tourSwipeLeftForAccountAutofill,
      description: l10n.tourSwipeLeftToOpenYourProfileEnableAutofill,
    ),
    TourStepSpec(
      id: 'customize-quick-view',
      icon: Symbols.tune,
      alignment: Alignment.topCenter,
      title: l10n.tourCustomizeQuickView,
      description: l10n.tourTapCustomizeToPinFrequentGroupsSwipeThe,
    ),
    TourStepSpec(
      id: 'folders-add-item',
      icon: Symbols.folder_open,
      alignment: Alignment.bottomCenter,
      title: l10n.tourFoldersAddNewItem,
      description: l10n.tourGroupItemsIntoFoldersWithCreateOrTap,
    ),
  ];

  static List<TourStepSpec> vaultPlusTour(AppLocalizations l10n) => [
    TourStepSpec(
      id: 'vp-autolock',
      icon: Symbols.lock,
      alignment: Alignment.topCenter,
      title: l10n.tourAutoLockLockNow,
      description: l10n.tourVaultLocksAgainWhenTheCountdownEndsTap,
    ),
    TourStepSpec(
      id: 'vp-ram-camera',
      icon: Symbols.document_scanner,
      alignment: Alignment.center,
      title: l10n.tourRAMOnlyPrivateCamera,
      description: l10n.tourCaptureIDsAndPassportsStraightIntoEncryptedRAM,
    ),
    TourStepSpec(
      id: 'vp-filter-view',
      icon: Symbols.grid_view,
      alignment: Alignment.center,
      title: l10n.tourFilterGridListToggle,
      description: l10n.tourFilterDocumentsByIDPassportOrFinanceOr,
    ),
    TourStepSpec(
      id: 'vp-add-encrypted',
      icon: Symbols.add_photo_alternate,
      alignment: Alignment.bottomCenter,
      title: l10n.tourAddEncryptedDocuments,
      description: l10n.tourTapToCaptureWithTheRAMCameraPick,
    ),
  ];
}
