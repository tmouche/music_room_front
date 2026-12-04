import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:music_room/core/utils/exception.dart';
import 'package:music_room/features/auth/impl_repository.dart';
import 'package:music_room/features/auth/provider.dart';
import 'package:music_room/screens/profile/widgets/music_taste_modal.dart';
import 'package:music_room/screens/profile/widgets/style_card.dart';

class _GenresAuthRepository extends AuthRepository {
  bool refuse = false;

  @override
  Future<Map<String, dynamic>> login(String email, String password) async =>
      {'access_token': 'access', 'refresh_token': 'refresh'};

  @override
  Future<Map<String, dynamic>> fetchUser() async => {
        'id': 'me', 'username': 'me', 'email': 'me@example.com',
        'favorite_genres': ['rock'],
      };

  @override
  Future<void> updateFavoriteGenres(List<String>? favoriteGenres) async {
    if (refuse) throw ApiException('Favorite genres are invalid', 422);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  late _GenresAuthRepository repo;
  late ProviderContainer container;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    repo = _GenresAuthRepository();
    container = ProviderContainer(overrides: [authRepositoryProvider.overrideWithValue(repo)]);
    await container.read(authProvider.notifier).login('me@example.com', 'pw');
  });

  tearDown(() => container.dispose());

  List<String> genres() => container.read(authProvider).user!.favoriteGenres;

  /// Taps the card of [style] ('electro' is off, 'rock' is on).
  Future<void> tap(WidgetTester tester, String style) async {
    tester.view.physicalSize = const Size(400, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: Scaffold(body: MusicTasteModal())),
    ));
    final card = find.byWidgetPredicate((w) => w is StyleCard && w.styleName == style);
    await tester.tap(find.ancestor(of: card, matching: find.byType(TextButton)));
    await tester.pumpAndSettle();
  }

  testWidgets('a refused addition leaves the genres as they were', (tester) async {
    repo.refuse = true;
    await tap(tester, 'electro');
    expect(genres(), ['rock']);
  });

  testWidgets('a refused removal leaves the genres as they were', (tester) async {
    repo.refuse = true;
    await tap(tester, 'rock');
    expect(genres(), ['rock']);
  });

  testWidgets('an accepted addition and removal update the genres', (tester) async {
    await tap(tester, 'electro');
    expect(genres(), ['rock', 'electro']);
    await tap(tester, 'rock');
    expect(genres(), ['electro']);
  });
}
