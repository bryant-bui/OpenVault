import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/router/tab_back_stack.dart';
import 'package:openvault_app/core/widgets/floating_pill_nav_bar.dart';

void main() {
  // Each test starts from a fresh unlock on Home.
  setUp(() => TabBackStack.visit(MainTab.home, freshUnlock: true));

  test('back walks tab history in reverse, Home last, then exits', () {
    TabBackStack.visit(MainTab.vaultPlus);
    TabBackStack.visit(MainTab.items);
    expect(TabBackStack.canExit(MainTab.items), isFalse);

    expect(TabBackStack.backTarget(MainTab.items), MainTab.vaultPlus);
    TabBackStack.visit(MainTab.vaultPlus); // arrival via back
    expect(TabBackStack.backTarget(MainTab.vaultPlus), MainTab.home);
    TabBackStack.visit(MainTab.home); // arrival via back

    expect(TabBackStack.canExit(MainTab.home), isTrue);
    expect(TabBackStack.backTarget(MainTab.home), isNull);
  });

  test('back from a single non-home tab lands on Home', () {
    TabBackStack.visit(MainTab.items);
    expect(TabBackStack.backTarget(MainTab.items), MainTab.home);
  });

  test('re-selecting Home clears history so back exits', () {
    TabBackStack.visit(MainTab.vaultPlus);
    TabBackStack.visit(MainTab.items);
    TabBackStack.visit(MainTab.home);
    expect(TabBackStack.debugStack, [MainTab.home]);
    expect(TabBackStack.canExit(MainTab.home), isTrue);
  });

  test('re-selecting a visited tab truncates above it', () {
    TabBackStack.visit(MainTab.vaultPlus);
    TabBackStack.visit(MainTab.items);
    TabBackStack.visit(MainTab.vaultPlus);
    expect(TabBackStack.debugStack, [MainTab.home, MainTab.vaultPlus]);
    expect(TabBackStack.backTarget(MainTab.vaultPlus), MainTab.home);
  });

  test('fresh unlock on a start tab resets stale history', () {
    TabBackStack.visit(MainTab.vaultPlus);
    TabBackStack.visit(MainTab.items, freshUnlock: true);
    expect(TabBackStack.debugStack, [MainTab.home, MainTab.items]);
    expect(TabBackStack.backTarget(MainTab.items), MainTab.home);
  });

  test('unrecorded arrival falls back to Home instead of exiting', () {
    expect(TabBackStack.backTarget(MainTab.vaultPlus), MainTab.home);
    TabBackStack.visit(MainTab.home); // arrival via back
    expect(TabBackStack.canExit(MainTab.home), isTrue);
  });
}
