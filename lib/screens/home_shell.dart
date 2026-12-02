import 'package:material_ui/material_ui.dart';

import '../models/word_entry.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/language_pair_selector.dart';
import '../widgets/memory_logo.dart';
import 'chat_tab.dart';
import 'games_tab.dart';
import 'settings_screen.dart';
import 'texts_tab.dart';
import 'vocab_tab.dart';

/// Main 4-tab Android scaffold — Memory platform.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.controller});

  final AppController controller;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tabIndex = 0;
  bool _settingsOpen = false;
  int? _gamesDeckId;
  int _gamesSelectionRequest = 0;

  void _openSettings() {
    if (_tabIndex == 3) setState(() => _settingsOpen = true);
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => SettingsScreen(controller: widget.controller),
          ),
        )
        .whenComplete(() {
          if (mounted && _settingsOpen) {
            setState(() => _settingsOpen = false);
          }
        });
  }

  void _onDestinationSelected(int index) {
    setState(() => _tabIndex = index);
    if (index == 2) {
      widget.controller.cleanupExpiredTexts();
    }
  }

  void _openGamesForDeck(int deckId) {
    setState(() {
      _gamesDeckId = deckId;
      _gamesSelectionRequest++;
      _tabIndex = 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;

        if (ctrl.isLoading) {
          return Scaffold(
            backgroundColor: AppTheme.background,
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const MemoryLogo(size: 58),
                  const SizedBox(height: 18),
                  const Text(
                    'Memory',
                    style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.primary,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Lug\'at bazasi yuklanmoqda...',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppTheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        if (ctrl.initError != null) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: AppTheme.tertiaryContainer,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Icon(
                        Icons.error_outline_rounded,
                        size: 32,
                        color: AppTheme.tertiary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      ctrl.initError!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 15,
                        color: AppTheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: ctrl.init,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Qayta urinish'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        // ── Main scaffold ─────────────────────────────────────────────────
        final masterCount = ctrl.activePairWords
            .where((w) => w.status == WordStatus.mastered)
            .length;
        final totalCount = ctrl.activePairWords.length;

        return Scaffold(
          backgroundColor: AppTheme.background,
          appBar: AppBar(
            backgroundColor: AppTheme.surfaceContainerLowest,
            titleSpacing: 16,
            title: Row(
              children: [
                const MemoryLogo(size: 36),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Memory',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 17.5,
                          letterSpacing: -0.3,
                          color: AppTheme.onSurface,
                        ),
                      ),
                      Text(
                        '$totalCount so\'z • $masterCount yodlandi',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              LanguagePairSelector(
                selectedPair: ctrl.selectedPair,
                onChanged: ctrl.setSelectedPair,
                compact: true,
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Sozlamalar',
                icon: const Icon(Icons.tune_rounded),
                onPressed: _openSettings,
                color: AppTheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(3),
              child: totalCount > 0
                  ? LinearProgressIndicator(
                      value: masterCount / totalCount,
                      backgroundColor: AppTheme.surfaceContainer,
                      color: AppTheme.secondary,
                      minHeight: 3,
                    )
                  : const SizedBox(height: 3),
            ),
          ),
          body: IndexedStack(
            index: _tabIndex,
            children: [
              VocabTab(
                controller: ctrl,
                onOpenSettings: _openSettings,
                onOpenGames: _openGamesForDeck,
              ),
              GamesTab(
                controller: ctrl,
                initialDeckId: _gamesDeckId,
                selectionRequest: _gamesSelectionRequest,
              ),
              TextsTab(controller: ctrl, onOpenSettings: _openSettings),
              ChatTab(
                controller: ctrl,
                onOpenSettings: _openSettings,
                isActive: _tabIndex == 3 && !_settingsOpen,
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tabIndex,
            onDestinationSelected: _onDestinationSelected,
            backgroundColor: AppTheme.surfaceContainerLowest,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.menu_book_outlined),
                selectedIcon: Icon(Icons.menu_book_rounded),
                label: 'Lug\'at',
              ),
              NavigationDestination(
                icon: Icon(Icons.extension_outlined),
                selectedIcon: Icon(Icons.extension_rounded),
                label: 'O\'yinlar',
              ),
              NavigationDestination(
                icon: Icon(Icons.auto_stories_outlined),
                selectedIcon: Icon(Icons.auto_stories_rounded),
                label: 'Matnlar',
              ),
              NavigationDestination(
                icon: Icon(Icons.smart_toy_outlined),
                selectedIcon: Icon(Icons.smart_toy_rounded),
                label: 'Suhbat',
              ),
            ],
          ),
        );
      },
    );
  }
}
