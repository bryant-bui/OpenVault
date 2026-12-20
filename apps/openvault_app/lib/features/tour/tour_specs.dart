import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/widgets/tour_coachmark_overlay.dart';
import '../../l10n/app_localizations.dart';

/// Card alignment sits opposite the feature it describes so the
/// target stays visible under the dim. Stitch Tour 1–9 (134–142) + Vault+ Tour 1–4 (143–146), verbatim VI copy.
/// EN is a translation of the same steps. The Vault+ step 1 Stitch text says
/// "đổi mã PIN"; design-system.md forbids legacy PIN terminology for Vault+,
/// so it reads "đổi mật khẩu chính" here.
class OpenVaultTourSpecs {
  static List<TourStepSpec> mobileTour(AppLocalizations l10n) => [
    TourStepSpec(
      id: 'context-filters',
      cardTop: 204,
      icon: Symbols.tune,
      alignment: Alignment.bottomCenter,
      title: l10n.tourContextFilters,
      description: l10n.tourQuicklyFilterAccountsByWorkPersonalFinanceOr,
    ),
    TourStepSpec(
      id: 'security-score-watchtower',
      cardTop: 476,
      icon: Symbols.radar,
      alignment: Alignment.bottomCenter,
      title: l10n.tourSafetyScoreWatchtower,
      description: l10n.tourTapToCheckWeakOrReusedPasswordsAnd,
    ),
    TourStepSpec(
      id: 'search-swipe-right',
      cardTop: 544,
      icon: Symbols.search,
      alignment: Alignment.topCenter,
      title: l10n.tourSearchSwipeRight,
      description: l10n.tourSwipeRightOrTapTheSearchBarTo,
    ),
    TourStepSpec(
      id: 'favorites-2fa',
      cardTop: 272,
      icon: Symbols.star,
      alignment: Alignment.topCenter,
      title: l10n.tourFavorites1Tap2FA,
      description: l10n.tourQuicklyCopyPinnedAccountsAnd2FACodesRight,
    ),
    TourStepSpec(
      id: 'items-vault-plus',
      cardBottom: 112,
      icon: Symbols.shield_lock,
      alignment: Alignment.topCenter,
      title: l10n.tourItemsVaultVaultSafe,
      description: l10n.tourSwitchQuicklyBetweenTheRegularItemVaultAnd,
    ),
    TourStepSpec(
      id: 'quick-menu',
      cardBottom: 144,
      icon: Symbols.add_circle,
      alignment: Alignment.topCenter,
      title: l10n.tourTapOrHoldForQuickMenu,
      description: l10n.tourTapToAddANewItemHoldFor,
    ),
    TourStepSpec(
      id: 'account-autofill-swipe-left',
      cardTop: 80,
      icon: Symbols.account_circle,
      alignment: Alignment.bottomCenter,
      title: l10n.tourSwipeLeftForAccountAutofill,
      description: l10n.tourSwipeLeftToOpenYourProfileEnableAutofill,
    ),
    TourStepSpec(
      id: 'customize-quick-view',
      cardTop: 240,
      scrollControllerId: 'home-scroll',
      scrollToBottom: true,
      icon: Symbols.tune,
      alignment: Alignment.topCenter,
      title: l10n.tourCustomizeQuickView,
      description: l10n.tourTapCustomizeToPinFrequentGroupsSwipeThe,
    ),
    TourStepSpec(
      id: 'folders-add-item',
      targetId: 'kho-folders',
      cardTop: 288,
      scrollControllerId: 'kho-scroll',
      scrollToBottom: true,
      icon: Symbols.folder_open,
      alignment: Alignment.topCenter,
      title: l10n.tourFoldersAddNewItem,
      description: l10n.tourGroupItemsIntoFoldersWithCreateOrTap,
    ),
  ];

  static List<TourStepSpec> vaultPlusTour(AppLocalizations l10n) => [
    TourStepSpec(
      id: 'vp-autolock',
      cardTop: 96,
      icon: Symbols.lock,
      alignment: Alignment.bottomCenter,
      title: l10n.tourAutoLockLockNow,
      description: l10n.tourVaultLocksAgainWhenTheCountdownEndsTap,
    ),
    TourStepSpec(
      id: 'vp-ram-camera',
      cardTop: 320,
      icon: Symbols.document_scanner,
      alignment: Alignment.bottomCenter,
      title: l10n.tourRAMOnlyPrivateCamera,
      description: l10n.tourCaptureIDsAndPassportsStraightIntoEncryptedRAM,
    ),
    TourStepSpec(
      id: 'vp-filter-view',
      cardTop: 112,
      icon: Symbols.grid_view,
      alignment: Alignment.bottomCenter,
      title: l10n.tourFilterGridListToggle,
      description: l10n.tourFilterDocumentsByIDPassportOrFinanceOr,
    ),
    TourStepSpec(
      id: 'vp-add-encrypted',
      cardBottom: 112,
      icon: Symbols.add_photo_alternate,
      alignment: Alignment.topCenter,
      title: l10n.tourAddEncryptedDocuments,
      description: l10n.tourTapToCaptureWithTheRAMCameraPick,
    ),
  ];
}
