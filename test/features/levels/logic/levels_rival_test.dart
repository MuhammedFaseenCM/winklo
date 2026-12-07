import 'package:flutter_test/flutter_test.dart';
import 'package:winklo/domain/entities/leaderboard_entry.dart';
import 'package:winklo/features/leaderboard/logic/mini_leaderboard_slice.dart';
import 'package:winklo/features/levels/logic/levels_rival.dart';
import 'package:winklo/features/levels/view/widgets/levels_board_sheet.dart';

LeaderboardEntry _e(String uid, int rank, int stars) => LeaderboardEntry(
  uid: uid,
  displayName: uid,
  timeSeconds: 0,
  updatedAt: DateTime(2026),
  rank: rank,
  stars: stars,
);

LevelsRival _of(
  List<LeaderboardEntry> entries, {
  String? uid = 'me',
  bool scoped = false,
  int limit = 50,
}) => LevelsRival.of(
  loading: false,
  failed: false,
  entries: entries,
  uid: uid,
  scoped: scoped,
  limit: limit,
);

void main() {
  test('loading and failure come first', () {
    expect(
      LevelsRival.of(
        loading: true,
        failed: false,
        entries: const [],
        uid: 'me',
        scoped: false,
        limit: 50,
      ).kind,
      LevelsRivalKind.loading,
    );
    expect(
      LevelsRival.of(
        loading: false,
        failed: true,
        entries: const [],
        uid: 'me',
        scoped: false,
        limit: 50,
      ).kind,
      LevelsRivalKind.offline,
    );
  });

  test('signed out: who leads', () {
    final rival = _of([_e('a', 1, 9)], uid: null);
    expect(rival.kind, LevelsRivalKind.signedOut);
    expect(rival.leader?.uid, 'a');
  });

  test('chasing: the nearest better rank and the stars to it', () {
    final rival = _of([_e('a', 1, 9), _e('b', 2, 7), _e('me', 3, 4)]);
    expect(rival.kind, LevelsRivalKind.chasing);
    expect(rival.ahead?.uid, 'b');
    expect(rival.starsBehind, 3);
  });

  test('a tie on rank is not the one to pass', () {
    final rival = _of([_e('a', 1, 9), _e('b', 2, 4), _e('me', 2, 4)]);
    expect(rival.ahead?.uid, 'a');
    expect(rival.starsBehind, 5);
  });

  test('level on stars, ranked below on time', () {
    final rival = _of([_e('a', 1, 4), _e('me', 2, 4)]);
    expect(rival.kind, LevelsRivalKind.chasing);
    expect(rival.starsBehind, 0);
  });

  test('leading: stars ahead of second', () {
    final rival = _of([_e('me', 1, 9), _e('b', 2, 6)]);
    expect(rival.kind, LevelsRivalKind.leading);
    expect(rival.starsAhead, 3);
  });

  test('off a full board: below the top; off a short one: join', () {
    final full = _of([_e('a', 1, 9), _e('b', 2, 8)], limit: 2);
    expect(full.kind, LevelsRivalKind.belowTop);
    expect(full.last?.uid, 'b');
    expect(_of([_e('a', 1, 9)], limit: 2).kind, LevelsRivalKind.join);
    // A league's board holds every member.
    expect(
      _of([_e('a', 1, 9), _e('b', 2, 8)], limit: 2, scoped: true).kind,
      LevelsRivalKind.join,
    );
  });

  group('sheet rows', () {
    List<Object> shape(List<MiniLeaderboardItem> items) => [
      for (final item in items)
        switch (item) {
          MiniLeaderboardGap() => '…',
          MiniLeaderboardEntryItem(:final entry) => entry.rank,
        },
    ];

    final board = [for (var r = 1; r <= 12; r++) _e('p$r', r, 20 - r)];

    test('you and two either side, after a gap from the podium', () {
      final entries = [...board]..[8] = _e('me', 9, 11);
      expect(shape(LevelsBoardSheet.rowsOf(entries, 'me')), [
        '…',
        7,
        8,
        9,
        10,
        11,
      ]);
    });

    test('right under the podium: no gap', () {
      final entries = [...board]..[4] = _e('me', 5, 15);
      expect(shape(LevelsBoardSheet.rowsOf(entries, 'me')), [4, 5, 6, 7]);
    });

    test('on the podium: the next two', () {
      final entries = [...board]..[1] = _e('me', 2, 18);
      expect(shape(LevelsBoardSheet.rowsOf(entries, 'me')), [4, 5]);
    });

    test('off the board: the five after the podium', () {
      expect(shape(LevelsBoardSheet.rowsOf(board, 'me')), [4, 5, 6, 7, 8]);
    });
  });
}
