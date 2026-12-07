import '../../../domain/entities/leaderboard_entry.dart';

/// What the Levels tab's rival bar says about the player's place on a
/// game's Levels board.
enum LevelsRivalKind {
  /// The board hasn't loaded yet.
  loading,

  /// The board couldn't be read.
  offline,

  /// Not signed in: the bar shows who leads.
  signedOut,

  /// Signed in, not on the board, and the board isn't full, so they aren't
  /// on it at all: the bar asks them to clear (or replay) a level.
  join,

  /// Signed in and not among the [LevelsRival.limit] rows read: they may
  /// be ranked further down.
  belowTop,

  /// On the board with someone ahead.
  chasing,

  /// On the board in first place.
  leading,
}

/// The rival bar's reading of a Levels board for the signed-in player.
class LevelsRival {
  const LevelsRival._(
    this.kind, {
    this.me,
    this.ahead,
    this.behind,
    this.leader,
    this.last,
    this.limit = 0,
  });

  final LevelsRivalKind kind;

  /// The player's entry ([chasing], [leading]).
  final LeaderboardEntry? me;

  /// The nearest entry ranked above the player ([chasing]).
  final LeaderboardEntry? ahead;

  /// The nearest entry ranked below the player, if any.
  final LeaderboardEntry? behind;

  /// The board's first entry, if any.
  final LeaderboardEntry? leader;

  /// The board's last row read ([belowTop]).
  final LeaderboardEntry? last;

  /// How many rows the board reads at most ([belowTop]).
  final int limit;

  /// Stars the player trails [ahead] by ([chasing]); 0 when level on stars
  /// (ranked below on levels cleared or time).
  int get starsBehind =>
      ((ahead?.stars ?? 0) - (me?.stars ?? 0)).clamp(0, 1 << 30);

  /// Stars the player leads [behind] by ([leading]).
  int get starsAhead =>
      ((me?.stars ?? 0) - (behind?.stars ?? 0)).clamp(0, 1 << 30);

  /// Reads [entries] (ranked 1…n, as the board gives them) for [uid].
  ///
  /// [scoped] is a league's board: it holds every member, so a player
  /// missing from it is never [belowTop]. [limit] is how many rows an
  /// everyone board reads.
  factory LevelsRival.of({
    required bool loading,
    required bool failed,
    required List<LeaderboardEntry> entries,
    required String? uid,
    required bool scoped,
    required int limit,
  }) {
    if (failed) return const LevelsRival._(LevelsRivalKind.offline);
    if (loading) return const LevelsRival._(LevelsRivalKind.loading);
    final leader = entries.isEmpty ? null : entries.first;
    if (uid == null) {
      return LevelsRival._(LevelsRivalKind.signedOut, leader: leader);
    }
    final index = entries.indexWhere((e) => e.uid == uid);
    if (index < 0) {
      if (!scoped && entries.length >= limit) {
        return LevelsRival._(
          LevelsRivalKind.belowTop,
          leader: leader,
          last: entries.last,
          limit: limit,
        );
      }
      return LevelsRival._(LevelsRivalKind.join, leader: leader);
    }
    final me = entries[index];
    // Ties share a rank: the one to pass is the nearest with a better rank.
    LeaderboardEntry? ahead;
    for (var i = index - 1; i >= 0; i--) {
      if (entries[i].rank < me.rank) {
        ahead = entries[i];
        break;
      }
    }
    final behind = index + 1 < entries.length ? entries[index + 1] : null;
    return LevelsRival._(
      ahead == null ? LevelsRivalKind.leading : LevelsRivalKind.chasing,
      me: me,
      ahead: ahead,
      behind: behind,
      leader: leader,
    );
  }
}
