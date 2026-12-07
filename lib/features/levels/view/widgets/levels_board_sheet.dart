import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/play_mode_route.dart';
import '../../../../core/strings/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_icon.dart';
import '../../../../domain/entities/leaderboard_entry.dart';
import '../../../../domain/entities/leaderboard_period.dart';
import '../../../../domain/leaderboard_limits.dart';
import '../../../../domain/repositories/league_repository.dart';
import '../../../leaderboard/cubit/leaderboard_cubit.dart';
import '../../../leaderboard/cubit/leaderboard_state.dart';
import '../../../leaderboard/logic/board_layout.dart';
import '../../../leaderboard/logic/mini_leaderboard_slice.dart';
import '../../../leaderboard/view/widgets/leaderboard_levels_note.dart';
import '../../../leaderboard/view/widgets/leaderboard_podium.dart';
import '../../../leaderboard/view/widgets/leaderboard_scope_sheet.dart';
import '../../../leaderboard/view/widgets/leaderboard_table.dart';
import '../../../leaderboard/view/widgets/player_card_sheet.dart';

/// The rival bar pulled up: [cubit]'s Levels board for [gameId] (the
/// podium, then the player and their neighbours), the scope picker, and the
/// way on: the full board, or [playNumber]'s level through [onPlay].
Future<void> showLevelsBoardSheet(
  BuildContext context, {
  required LeaderboardCubit cubit,
  required String gameId,
  int? playNumber,
  VoidCallback? onPlay,
}) {
  final router = GoRouter.of(context);
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: ZipColors.wall,
    builder: (sheetContext) => BlocProvider.value(
      value: cubit,
      child: LevelsBoardSheet(
        gameId: gameId,
        playNumber: playNumber,
        onFullBoard: () {
          Navigator.of(sheetContext).pop();
          router.go(levelsBoardLocationFor(gameId), extra: levelsVisitToken());
        },
        onPlay: onPlay == null
            ? null
            : () {
                Navigator.of(sheetContext).pop();
                onPlay();
              },
      ),
    ),
  );
}

/// The board sheet's body; reads the [LeaderboardCubit] above it.
class LevelsBoardSheet extends StatelessWidget {
  const LevelsBoardSheet({
    super.key,
    required this.gameId,
    required this.onFullBoard,
    this.playNumber,
    this.onPlay,
  });

  final String gameId;
  final VoidCallback onFullBoard;
  final int? playNumber;
  final VoidCallback? onPlay;

  /// The rows under the podium: the player and two either side, or, off
  /// the board, the next few after the podium.
  static List<MiniLeaderboardItem> rowsOf(
    List<LeaderboardEntry> entries,
    String? uid,
  ) {
    final onBoard = uid != null && entries.any((e) => e.uid == uid);
    if (!onBoard) {
      return [
        for (final e in entries.skip(leaderboardPodiumSize).take(5))
          MiniLeaderboardEntryItem(e),
      ];
    }
    final items = sliceLeaderboardForMini(entries: entries, currentUid: uid);
    // The podium already shows the top three (and the gap after them).
    final rest = items
        .skipWhile(
          (item) =>
              item is MiniLeaderboardEntryItem &&
              item.entry.rank <= leaderboardPodiumSize,
        )
        .toList();
    // A gap first only if the podium's last place isn't right above.
    final first = rest.isEmpty ? null : rest.first;
    if (first is MiniLeaderboardGap && rest.length > 1) {
      final next = rest[1];
      if (next is MiniLeaderboardEntryItem &&
          next.entry.rank <= leaderboardPodiumSize + 1) {
        rest.removeAt(0);
      }
    }
    return rest;
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final height = MediaQuery.sizeOf(context).height;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: height * 0.85),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppStrings.levelsBoardTitle(
                            AppStrings.gameTitle(gameId),
                          ),
                          style: textTheme.titleMedium?.copyWith(
                            color: ZipColors.onInk,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          AppStrings.levelsBoardSubtitle,
                          style: textTheme.bodySmall?.copyWith(
                            color: ZipColors.inkSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const _ScopeButton(),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(child: _Board(gameId: gameId)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onFullBoard,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: Text(AppStrings.levelsBoardFull),
                    ),
                  ),
                  if (onPlay != null && playNumber != null) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: onPlay,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                        icon: const AppIcon(AppIcons.play, size: 18),
                        label: Text(AppStrings.levelsBoardPlay(playNumber!)),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Everyone or a league, as on the Leaderboard tab; only when there are
/// leagues to pick from.
class _ScopeButton extends StatelessWidget {
  const _ScopeButton();

  @override
  Widget build(BuildContext context) {
    if (context.read<LeagueRepository?>() == null) {
      return const SizedBox.shrink();
    }
    return BlocBuilder<LeaderboardCubit, LeaderboardState>(
      buildWhen: (a, b) =>
          a.leagueId != b.leagueId ||
          a.leagues != b.leagues ||
          a.currentUid != b.currentUid,
      builder: (context, state) {
        if (state.currentUid == null) return const SizedBox.shrink();
        final label = state.league?.name ?? AppStrings.leaderboardScopeEveryone;
        return TextButton.icon(
          onPressed: () => _pick(context),
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            foregroundColor: ZipColors.onInk,
          ),
          icon: const AppIcon(AppIcons.expand, size: 14),
          iconAlignment: IconAlignment.end,
          label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        );
      },
    );
  }

  Future<void> _pick(BuildContext context) async {
    final cubit = context.read<LeaderboardCubit>();
    final router = GoRouter.of(context);
    final choice = await showLeaderboardScopeSheet(
      context,
      leagues: cubit.state.leagues,
      selectedLeagueId: cubit.state.leagueId,
    );
    if (choice == null || cubit.isClosed) return;
    if (choice.manageLeagues) {
      unawaited(router.push('/leagues'));
      return;
    }
    cubit.selectLeague(choice.leagueId);
  }
}

class _Board extends StatelessWidget {
  const _Board({required this.gameId});

  final String gameId;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<LeaderboardCubit, LeaderboardState>(
      builder: (context, state) {
        if (state.status == LeaderboardStatus.loading) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (state.status == LeaderboardStatus.failure) {
          return _Message(
            text: AppStrings.levelsRivalOffline,
            onRetry: () => context.read<LeaderboardCubit>().retry(),
          );
        }
        final entries = state.entries;
        final uid = state.currentUid;
        final onBoard = uid != null && entries.any((e) => e.uid == uid);
        // A player missing from a full board may be ranked below it.
        final showNote =
            uid != null &&
            !onBoard &&
            state.leagueId == null &&
            entries.length < leaderboardDailyLimit;
        if (entries.isEmpty) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Message(text: AppStrings.leaderboardLevelsEmpty),
              if (showNote) LeaderboardLevelsNote(gameId: gameId),
            ],
          );
        }
        void open(LeaderboardEntry entry) => showPlayerCardSheet(
          context,
          entry: entry,
          gameId: gameId,
          period: LeaderboardPeriod.levels,
          isYou: entry.uid == uid,
        );
        final rows = LevelsBoardSheet.rowsOf(entries, uid);
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LeaderboardPodium(
                entries: entries,
                period: LeaderboardPeriod.levels,
                gameId: gameId,
                currentUid: uid,
                onTap: open,
              ),
              const SizedBox(height: 10),
              if (rows.isNotEmpty)
                DecoratedBox(
                  decoration: leaderboardTableDecoration(),
                  child: Column(
                    children: [
                      for (var i = 0; i < rows.length; i++)
                        switch (rows[i]) {
                          MiniLeaderboardGap() => const _GapRow(),
                          MiniLeaderboardEntryItem(:final entry) =>
                            LeaderboardTableRow(
                              entry: entry,
                              period: LeaderboardPeriod.levels,
                              gameId: gameId,
                              isYou: entry.uid == uid,
                              showDivider:
                                  i < rows.length - 1 &&
                                  rows[i + 1] is MiniLeaderboardEntryItem,
                              onTap: () => open(entry),
                            ),
                        },
                    ],
                  ),
                ),
              if (showNote) ...[
                const SizedBox(height: 10),
                LeaderboardLevelsNote(gameId: gameId),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// "···" between parts of the board that don't meet.
class _GapRow extends StatelessWidget {
  const _GapRow();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 24,
      child: Center(
        child: Text(
          '···',
          style: TextStyle(color: ZipColors.inkSoft, letterSpacing: 4),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.onRetry});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(color: ZipColors.onInk),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const AppIcon(AppIcons.refresh),
              label: Text(AppStrings.retry),
            ),
          ],
        ],
      ),
    );
  }
}
