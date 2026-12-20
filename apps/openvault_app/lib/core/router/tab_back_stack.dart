import '../widgets/floating_pill_nav_bar.dart';

/// Back history for the three main tabs.
///
/// The tabs are sibling top-level routes (`/home`, `/vault-plus`,
/// `/items`) switched with `context.go`, so the Navigator stack
/// holds only the current tab and a system back swipe on Vault+
/// or Kho used to exit the app immediately. This stack records
/// the tab visit order instead: back walks it in reverse and
/// Home always sits at the bottom, so the last back lands on
/// Home and only the next one exits the app.
///
/// Re-selecting a tab already in the stack truncates back to it
/// (Home -> Vault+ -> Kho -> Home leaves just [home], so back on
/// Home exits instead of bouncing back into Kho).
/// True when system back should close the open Vault+ folder and
/// return to the Vault+ list instead of walking the tab history
/// (folder detail is selectedFolder state, not a route, so without
/// this back from a folder landed on Home). Only while Vault+ is
/// unlocked and the folder is actually showing.
bool shouldCloseVaultPlusFolder({
  required MainTab tab,
  required bool isUnlocked,
  required String? selectedFolder,
}) => tab == MainTab.vaultPlus && isUnlocked && selectedFolder != null;

/// One-level-at-a-time Vault+ back (Bùi 2026-12-20): system back
/// reverses the last Vault+ action before walking tab history —
/// close search, then clear the label filter, then close the
/// folder, then (none) the tab history takes over.
enum VaultPlusBackAction {
  none,
  closeSearch,
  clearCategory,
  clearLabel,
  closeFolder,
}

VaultPlusBackAction vaultPlusBackAction({
  required MainTab tab,
  required bool isUnlocked,
  required bool searchActive,
  required String? selectedLabel,
  required String? selectedFolder,
  bool categoryActive = false,
}) {
  if (tab != MainTab.vaultPlus || !isUnlocked) {
    return VaultPlusBackAction.none;
  }
  if (searchActive) return VaultPlusBackAction.closeSearch;
  // A category chip can be picked inside a folder, so it is the
  // most recent layer and clears before the folder closes.
  if (categoryActive) return VaultPlusBackAction.clearCategory;
  if (selectedFolder != null) return VaultPlusBackAction.closeFolder;
  if (selectedLabel != null) return VaultPlusBackAction.clearLabel;
  return VaultPlusBackAction.none;
}

class TabBackStack {
  TabBackStack._();

  static final List<MainTab> _stack = [MainTab.home];
  static bool _fromBack = false;

  /// Current stack, bottom first. Exposed for tests/diagnostics.
  static List<MainTab> get debugStack => List.unmodifiable(_stack);

  /// Record arriving on [tab] other than via [backTarget].
  ///
  /// [freshUnlock] resets the history: after unlocking, back must
  /// not wander into tabs visited before the vault was locked.
  static void visit(MainTab tab, {bool freshUnlock = false}) {
    if (_fromBack) {
      // backTarget already left the stack ending at this tab.
      _fromBack = false;
      return;
    }
    if (freshUnlock || tab == MainTab.home) {
      _stack
        ..clear()
        ..add(MainTab.home);
      if (tab != MainTab.home) _stack.add(tab);
      return;
    }
    final existing = _stack.indexOf(tab);
    if (existing >= 0) {
      _stack.removeRange(existing + 1, _stack.length);
      return;
    }
    if (_stack.isEmpty || _stack.first != MainTab.home) {
      _stack.insert(0, MainTab.home);
    }
    _stack.add(tab);
  }

  /// True only on Home with no tab history left: the system back
  /// gesture may exit the app. Everywhere else back is handled
  /// by [backTarget].
  static bool canExit(MainTab current) =>
      current == MainTab.home && _stack.length <= 1;

  /// Pop [current] and return the tab back should land on, or
  /// null when there is nowhere to go (Home, empty history).
  static MainTab? backTarget(MainTab current) {
    if (_stack.isNotEmpty && _stack.last == current) {
      _stack.removeLast();
    } else {
      // Arrived without a recorded visit (deep link / external
      // go): fall back to Home instead of exiting.
      _stack
        ..clear()
        ..add(MainTab.home);
      if (current == MainTab.home) return null;
      _fromBack = true;
      return MainTab.home;
    }
    if (_stack.isEmpty) _stack.add(MainTab.home);
    if (current == MainTab.home && _stack.length <= 1) return null;
    _fromBack = true;
    return _stack.last;
  }
}
