import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:music_room/core/model/friend.dart';
import 'package:music_room/core/model/user.dart';
import 'package:music_room/features/friend/provider.dart';
import 'package:music_room/features/friend/state.dart';
import 'package:music_room/screens/profile/other_profile.dart';

Friend _friendship({required bool pending}) => Friend(
      userId1: 'me',
      userId2: 'other',
      senderId: 'me',
      isPending: pending,
      friendId: 'other',
      isSender: true,
      username: 'other',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  Future<void> showProfile(WidgetTester tester, String privacy, {Friend? friendship}) async {
    tester.view.physicalSize = const Size(600, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(friendProvider.notifier).state =
        FriendState(friends: [?friendship]);
    final user = User(id: 'other', username: 'other', email: null, privacyLevel: privacy, favoriteGenres: ['rock']);
    final router = GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => OtherProfile(user: user))]);
    addTearDown(router.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pump();
  }

  testWidgets('Friends profile, not a friend: private', (tester) async {
    await showProfile(tester, 'Friends');
    expect(find.text('This profile is private'), findsOneWidget);
  });

  testWidgets('Friends profile, request still pending: private', (tester) async {
    await showProfile(tester, 'Friends', friendship: _friendship(pending: true));
    expect(find.text('This profile is private'), findsOneWidget);
  });

  testWidgets('Friends profile, accepted friend: the music tastes show', (tester) async {
    await showProfile(tester, 'Friends', friendship: _friendship(pending: false));
    expect(find.text('This profile is private'), findsNothing);
    expect(find.text('Music Tastes'), findsOneWidget);
  });

  testWidgets('Private profile: private, as before', (tester) async {
    await showProfile(tester, 'Private', friendship: _friendship(pending: false));
    expect(find.text('This profile is private'), findsOneWidget);
  });

  testWidgets('Public profile: the music tastes show, as before', (tester) async {
    await showProfile(tester, 'Public');
    expect(find.text('This profile is private'), findsNothing);
    expect(find.text('Music Tastes'), findsOneWidget);
  });
}
