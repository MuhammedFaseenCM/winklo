import 'package:flutter/material.dart';

import '../../../../core/strings/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_icon.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../domain/entities/leaderboard_entry.dart';
import '../../logic/levels_rival.dart';

/// The Levels tab's card over the dock: the player's place on the shown
/// game's Levels board and who to pass next. A tap, or a swipe up, opens
/// the board sheet.
class LevelsRivalBar extends StatelessWidget {
  const LevelsRivalBar({
    super.key,
    required this.rival,
    required this.gameTitle,
    required this.hasLocalStars,
    required this.onOpen,
  });

  /// The bar's height, so the map can keep its levels above it.
  static const double height = 84;

  final LevelsRival rival;
  final String gameTitle;

  /// Stars already earned on this device ([LevelsRivalKind.join]: replay
  /// to count them, rather than clear a level to join).
  final bool hasLocalStars;
  final VoidCallback onOpen;

  (String, String) get _lines {
    final me = rival.me;
    final ahead = rival.ahead;
    final behind = rival.behind;
    final leader = rival.leader;
    final leaderLine = leader == null
        ? AppStrings.leaderboardLevelsEmpty
        : AppStrings.levelsRivalLeader(leader.displayName, leader.stars ?? 0);
    return switch (rival.kind) {
      LevelsRivalKind.loading => (
        AppStrings.levelsBoardTitle(gameTitle),
        AppStrings.levelsRivalLoading,
      ),
      LevelsRivalKind.offline => (
        AppStrings.levelsBoardTitle(gameTitle),
        AppStrings.levelsRivalOffline,
      ),
      LevelsRivalKind.signedOut => (
        AppStrings.levelsBoardTitle(gameTitle),
        leaderLine,
      ),
      LevelsRivalKind.join => (
        AppStrings.levelsRivalJoinTitle(gameTitle),
        hasLocalStars
            ? AppStrings.leaderboardLevelsReplay
            : AppStrings.leaderboardLevelsJoin,
      ),
      LevelsRivalKind.belowTop => (
        AppStrings.levelsRivalBelowTop(rival.limit),
        AppStrings.levelsRivalCutoff(rival.last!.rank, rival.last!.stars ?? 0),
      ),
      LevelsRivalKind.chasing => (
        AppStrings.levelsRivalRank(me!.rank, gameTitle),
        rival.starsBehind == 0
            ? AppStrings.levelsRivalLevel(ahead!.displayName, ahead.rank)
            : AppStrings.levelsRivalBehind(
                rival.starsBehind,
                ahead!.displayName,
                ahead.rank,
              ),
      ),
      LevelsRivalKind.leading => (
        AppStrings.levelsRivalRank(me!.rank, gameTitle),
        behind == null
            ? AppStrings.levelsRivalAlone
            : AppStrings.levelsRivalAhead(rival.starsAhead, behind.displayName),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final (title, subtitle) = _lines;
    final me = rival.me;
    final ahead = rival.ahead;
    // How far to the next place: your stars against theirs.
    final progress =
        rival.kind == LevelsRivalKind.chasing && (ahead?.stars ?? 0) > 0
        ? ((me?.stars ?? 0) / ahead!.stars!).clamp(0.0, 1.0)
        : null;
    return Semantics(
      button: true,
      label: '$title. $subtitle',
      hint: AppStrings.levelsStarsToBoard,
      excludeSemantics: true,
      child: GestureDetector(
        // A swipe up opens the board, as a drag on the handle would.
        onVerticalDragEnd: (details) {
          if ((details.primaryVelocity ?? 0) < -200) onOpen();
        },
        child: Material(
          color: ZipColors.wall.withValues(alpha: 0.97),
          elevation: 8,
          shadowColor: Colors.black,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: ZipColors.ember.withValues(alpha: 0.45)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onOpen,
            // At least [height]; larger text grows it upwards over the map.
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: height),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: ZipColors.mistDeep,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _Badge(rank: me?.rank),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.titleSmall?.copyWith(
                                  color: ZipColors.onInk,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodySmall?.copyWith(
                                  color: ZipColors.inkSoft,
                                ),
                              ),
                              if (progress != null) ...[
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(3),
                                  child: LinearProgressIndicator(
                                    value: progress,
                                    minHeight: 4,
                                    color: ZipColors.star,
                                    backgroundColor: ZipColors.mistDeep,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        _Faces(
                          entries: [
                            ?ahead,
                            ?me,
                            if (rival.kind == LevelsRivalKind.leading)
                              ?rival.behind,
                            if (me == null) ?rival.leader,
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Your rank in an ember tile, or the board's icon when you have none.
class _Badge extends StatelessWidget {
  const _Badge({this.rank});

  final int? rank;

  @override
  Widget build(BuildContext context) {
    final rank = this.rank;
    return Container(
      constraints: const BoxConstraints(minWidth: 44),
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ZipColors.emberSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: rank == null
          ? const AppIcon(AppIcons.ranking, color: ZipColors.ember, size: 22)
          : Text(
              '#$rank',
              style: const TextStyle(
                color: ZipColors.ember,
                fontWeight: FontWeight.w800,
                fontSize: 16,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
    );
  }
}

/// Up to three overlapping avatars: the player and who's around them.
class _Faces extends StatelessWidget {
  const _Faces({required this.entries});

  final List<LeaderboardEntry> entries;

  @override
  Widget build(BuildContext context) {
    final shown = entries.take(3).toList();
    if (shown.isEmpty) return const SizedBox.shrink();
    const size = 28.0;
    const overlap = 8.0;
    return SizedBox(
      width: size + (shown.length - 1) * (size - overlap),
      height: size,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: i * (size - overlap),
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: ZipColors.wall, width: 2),
                ),
                child: UserAvatar(
                  displayName: shown[i].displayName,
                  photoUrl: shown[i].photoUrl,
                  avatarId: shown[i].avatarId,
                  radius: size / 2 - 2,
                  tintSeed: shown[i].uid,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
