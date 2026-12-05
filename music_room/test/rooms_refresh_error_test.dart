import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:music_room/core/model/room.dart';
import 'package:music_room/core/notification/provider.dart';
import 'package:music_room/core/utils/exception.dart';
import 'package:music_room/features/room/impl_repository.dart';
import 'package:music_room/features/room/provider.dart';
import 'package:music_room/screens/rooms/rooms.dart';
import 'package:music_room/widgets/scaffold_nav_bar.dart';

class _UnreachableRoomRepository extends RoomRepository {
  int refreshes = 0;

  @override
  Future<List<Room>> refreshRooms() async {
    refreshes++;
    throw ApiException('Could not connect to the server, try again later');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  late _UnreachableRoomRepository repo;
  late ProviderContainer container;

  setUp(() {
    repo = _UnreachableRoomRepository();
    container = ProviderContainer(overrides: [roomRepositoryProvider.overrideWithValue(repo)]);
  });

  tearDown(() => container.dispose());

  Future<List<Object>> openRooms(WidgetTester tester) async {
    tester.view.physicalSize = const Size(600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/rooms',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => ScaffoldWithNavBar(navigationShell: shell, routerState: state),
          branches: [
            StatefulShellBranch(routes: [GoRoute(path: '/rooms', builder: (_, _) => const RoomsPage())]),
            StatefulShellBranch(routes: [GoRoute(path: '/myRoom', builder: (_, _) => const SizedBox())]),
            StatefulShellBranch(routes: [GoRoute(path: '/profile', builder: (_, _) => const SizedBox())]),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pump();
    await tester.pump();
    final errors = <Object>[];
    for (Object? e = tester.takeException(); e != null; e = tester.takeException()) {
      errors.add(e);
    }
    return errors;
  }

  testWidgets('opening the rooms page: the failure is notified, nothing leaks', (tester) async {
    final leaked = await openRooms(tester);
    expect(leaked, isEmpty);
    expect(repo.refreshes, 1);
    expect(container.read(notificationProvider)?.title, 'Refresh room failed');
    expect(container.read(notificationProvider)?.description, 'Could not connect to the server, try again later');
  });

  testWidgets('tapping the Listen Now tab: the failure is notified, nothing leaks', (tester) async {
    await openRooms(tester);
    container.read(notificationProvider.notifier).state = null;
    await tester.tap(find.byIcon(CupertinoIcons.music_house));
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(repo.refreshes, 2);
    expect(container.read(notificationProvider)?.title, 'Refresh room failed');
    expect(container.read(notificationProvider)?.description, 'Could not connect to the server, try again later');
  });
}
