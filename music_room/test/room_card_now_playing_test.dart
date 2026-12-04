import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:music_room/app/theme/spacing.dart';
import 'package:music_room/core/model/room.dart';
import 'package:music_room/screens/rooms/widgets/rooms_card.dart';

final _listedRoom = {
  'id': 'room-1',
  'owner_id': 'owner',
  'name': "np's room",
  'is_public': true,
  'is_licensed': false,
  'current_track': 378695868,
  'current_position': 0,
  'is_playing': true,
  'now_playing': {
    'id': 378695868,
    'title': 'Starburster',
    'duration': 221,
    'audioQuality': null,
    'album': {'title': 'Romance', 'cover': '8c7271a7-e359-4457-9401-0c256faf3140'},
    'artists': [{'name': 'Fontaines D.C.'}],
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('Room.fromJson', () {
    test('reads now_playing, with its cover', () {
      final room = Room.fromJson(_listedRoom);
      expect(room.nowPlaying!.title, 'Starburster');
      expect(room.nowPlaying!.artist, 'Fontaines D.C.');
      expect(room.nowPlaying!.imageUrl,
          'https://resources.tidal.com/images/8c7271a7/e359/4457/9401/0c256faf3140/320x320.jpg');
    });

    test('leaves currentTrack to the WebSocket, or joining would not play', () {
      expect(Room.fromJson(_listedRoom).currentTrack, isNull);
    });

    test('a room with nothing playing', () {
      final room = Room.fromJson({..._listedRoom, 'now_playing': null, 'current_track': null});
      expect(room.nowPlaying, isNull);
    });
  });

  group('RoomCard', () {
    Future<void> show(WidgetTester tester, Room room) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(home: Scaffold(body: RoomCard(room: room))),
      ));
      await tester.pump();
    }

    testWidgets('shows the track playing, its artist and its cover', (tester) async {
      await show(tester, Room.fromJson(_listedRoom));
      expect(find.text('Starburster'), findsOneWidget);
      expect(find.text('Fontaines D.C.'), findsOneWidget);
      expect(find.byType(CachedNetworkImage), findsOneWidget);
    });

    testWidgets('the now playing block sits at the bottom of the card', (tester) async {
      await show(tester, Room.fromJson(_listedRoom));
      final card = tester.getRect(find.byType(RoomCard));
      final block = tester.getRect(find.ancestor(of: find.text('NOW PLAYING'), matching: find.byType(Container)).first);
      expect(card.bottom - block.bottom, closeTo(Spacing.md, 0.5));
    });

    testWidgets('no listener count any more', (tester) async {
      await show(tester, Room.fromJson(_listedRoom));
      expect(find.textContaining('listening'), findsNothing);
      expect(find.byIcon(Icons.people_outline), findsNothing);
    });

    testWidgets('nothing playing: the placeholder, no cover', (tester) async {
      await show(tester, Room.fromJson({..._listedRoom, 'now_playing': null}));
      expect(find.text('The owner is choosing..'), findsOneWidget);
      expect(find.byType(CachedNetworkImage), findsNothing);
    });
  });
}
