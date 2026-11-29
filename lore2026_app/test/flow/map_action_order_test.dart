import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lore2026_app/application/game_session.dart';
import 'package:lore2026_app/application/menu_flows.dart';
import 'package:lore2026_app/application/ports/host_binding.dart';
import 'package:lore2026_app/application/scripting/script_engine_adapter.dart';
import 'package:lore2026_app/application/tile_event_dispatcher.dart';
import 'package:lore2026_app/hd_game_main.dart';

import 'fake_hosts.dart';

class _WaitingMenu extends ScriptedUi {
  _WaitingMenu() : super((_) => 0);

  final selection = Completer<int>();
  int openings = 0;

  @override
  Future<int> showWindowMenu(
    List<String> items, {
    int initialChoice = 1,
    int enabledCount = -1,
    int? x,
    int? y,
  }) {
    openings++;
    return selection.future;
  }
}

class _DelayedDungeonScript extends DiskAssets {
  final loading = Completer<void>();
  final release = Completer<void>();

  @override
  Future<String> loadString(String path) async {
    if (path == 'assets/ep1/DungeonEvil.cm2') {
      loading.complete();
      await release.future;
    }
    return super.loadString(path);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final game = HDGameMain();
  final session = HDGameSession();
  final engine = HDScriptEngine();

  void bind(ScriptedUi ui, {DiskAssets? assets}) {
    HDHosts().bind(
      ui: ui,
      movement: InstantMovement(session.party.move),
      assets: assets ?? DiskAssets(),
    );
  }

  void requestDungeon() {
    engine.pendingNavigation = (
      path: 'E1_DungeonEvil',
      hasExplicit: true,
      nx: 24,
      ny: 43,
    );
  }

  tearDown(() {
    session.party.isMoving = false;
    session.resetToTitle();
    HDHosts().reset();
  });

  test('ESC cannot swallow the step onto the Panzer Viper trigger', () async {
    const encounterLine = '금속으로 된 어떤 적이 나타났다';
    final ui = _WaitingMenu()
      ..onLine = (line) {
        // The encounter entry is the assertion; the fight has its own tests.
        if (line.contains(encounterLine)) throw GameReloadException();
      };
    bind(ui);
    await session.init();
    requestDungeon();
    await engine.executePendingNavigation();

    // Feed the same in-flight state and completion order as HDPlayerSprite.
    session.party.isMoving = true;
    game.processKey(LogicalKeyboardKey.escape);
    final menusWhileMoving = ui.openings;
    session.party.move(0, -1);
    final tileEvent = game.checkTileEvent(session.party.x, session.party.y);
    session.party.isMoving = false;
    ui.selection.complete(0);
    await tileEvent;
    await Future<void>.delayed(Duration.zero);

    expect(menusWhileMoving, 0);
    expect(ui.lines.any((line) => line.contains(encounterLine)), isTrue);
  });

  test(
    'map commands wait for the destination script to finish loading',
    () async {
      final ui = ScriptedUi((_) => 0);
      final assets = _DelayedDungeonScript();
      bind(ui, assets: assets);
      await session.init();
      requestDungeon();
      final releaseSource = Completer<void>();
      final sourceAction = HDTileEventDispatcher().runExclusive(
        () => releaseSource.future,
      );
      final arriving = engine.executePendingNavigation();
      await assets.loading.future;
      releaseSource.complete();
      await sourceAction;
      try {
        expect(session.map, isNotNull); // The viewport may already render.
        expect(engine.executePendingNavigation(), same(arriving));
        await HDMenuFlows().showMainMenu();
        expect(game.isScriptRunning, isTrue);
        expect(ui.menus, isEmpty);
      } finally {
        assets.release.complete();
        await arriving;
      }

      expect(game.isScriptRunning, isFalse);
      expect((session.party.x, session.party.y), (24, 43));
      await HDMenuFlows().showMainMenu();
      expect(ui.menus, hasLength(1));
    },
  );
}
