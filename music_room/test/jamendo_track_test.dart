import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_room/core/model/track.dart';
import 'package:music_room/core/network/api_path.dart';
import 'package:music_room/features/room/impl_repository.dart';
import 'package:music_room/features/room/provider.dart';

class _JamendoSearchRepository extends RoomRepository {
  @override
  Future<Map<String, dynamic>> searchTrack(String query) async => {
        'items': [
          {
            'id': 1537377,
            'title': 'И это всё о нём',
            'duration': 253,
            'album': {'title': null, 'cover': 'https://usercontent.jamendo.com?type=album&id=175981&width=300&trackid=1537377'},
            'artists': [{'name': 'КЫНО'}],
          },
        ],
      };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a search answers {items: [...]}: the tracks are read', () async {
    final container = ProviderContainer(overrides: [
      roomRepositoryProvider.overrideWithValue(_JamendoSearchRepository()),
    ]);
    addTearDown(container.dispose);
    final tracks = await container.read(roomProvider.notifier).onSearchTrack('rock');
    expect(tracks.map((t) => t.title), ['И это всё о нём']);
    expect(tracks.single.artist, 'КЫНО');
    expect(tracks.single.imageUrl, startsWith('https://usercontent.jamendo.com'));
  });

  test('music routes are under /music', () {
    expect(ApiPath.musicSearchTrack('daft%20punk'), '/music/search/daft%20punk');
    expect(ApiPath.musicTrackStream('1214935'), '/music/track/1214935/stream-url');
  });

  test('a Jamendo track: its cover is already a full URL, used as is', () {
    const cover = 'https://usercontent.jamendo.com?type=album&id=145774&width=300&trackid=1214935';
    final track = Track.fromJson({
      'id': 1214935,
      'title': 'Wish You Were Here',
      'duration': 215,
      'album': {'title': 'Laid back', 'cover': cover},
      'artists': [{'name': 'Some Artist'}],
    });
    expect(track.imageUrl, cover);
    expect(track.title, 'Wish You Were Here');
    expect(track.artist, 'Some Artist');
    expect(track.duration, const Duration(seconds: 215));
  });

  test('a single without album name still gets its cover', () {
    const cover = 'https://usercontent.jamendo.com?type=track&id=42&width=300';
    final track = Track.fromJson({
      'id': 42,
      'title': 'Single',
      'duration': 180,
      'album': {'title': null, 'cover': cover},
      'artists': [{'name': 'Solo'}],
    });
    expect(track.imageUrl, cover);
  });

  test('no cover at all: no image', () {
    final track = Track.fromJson({'id': 7, 'title': 'Bare', 'duration': 60, 'album': null, 'artists': null});
    expect(track.imageUrl, isNull);
    expect(track.artist, 'Unknown Artist');
  });

  test('an old Tidal cover id still gives its image (cached tracks, fake data)', () {
    final track = Track.fromJson({
      'id': 1,
      'title': 'Old',
      'duration': 100,
      'album': {'cover': '8c7271a7-e359-4457-9401-0c256faf3140'},
    });
    expect(track.imageUrl,
        'https://resources.tidal.com/images/8c7271a7/e359/4457/9401/0c256faf3140/320x320.jpg');
  });
}
