import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/services/sync_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../colis/data/colis_model.dart';
import '../../../colis/data/colis_repository.dart';
import '../../../colis/presentation/widgets/colis_card.dart';
import '../../../colis/presentation/widgets/colis_form_sheet.dart';
import '../../../../app/router.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _authRepository = AuthRepository();
  final _colisRepository = ColisRepository();
  final _scrollController = ScrollController();

  final _items = <ColisModel>[];
  int _page = 0;
  bool _hasMore = true;
  bool _isLoadingMore = false;
  bool _isInitialLoading = true;
  StreamSubscription<int>? _countSub;

  String? _fullName;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadProfile();
    _loadFirstPage();
    // Écoute les changements de Drift (sync Firebase, ajout, suppression)
    _countSub = _colisRepository.watchCount().skip(1).listen((_) => _reload());
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _countSub?.cancel();
    super.dispose();
  }

  // ── Chargement ───────────────────────────────────────────────────────────────

  Future<void> _loadFirstPage() async {
    setState(() => _isInitialLoading = true);
    final items = await _colisRepository.getPage(0);
    if (!mounted) return;
    setState(() {
      _items
        ..clear()
        ..addAll(items);
      _page = 0;
      _hasMore = items.length == ColisRepository.pageSize;
      _isInitialLoading = false;
    });
  }

  /// Recharge depuis la page 0 (appelé après un changement externe).
  Future<void> _reload() async {
    final items = await _colisRepository.getPage(0);
    if (!mounted) return;
    setState(() {
      _items
        ..clear()
        ..addAll(items);
      _page = 0;
      _hasMore = items.length == ColisRepository.pageSize;
    });
  }

  Future<void> _loadNextPage() async {
    if (_isLoadingMore || !_hasMore) return;
    setState(() => _isLoadingMore = true);
    final nextPage = _page + 1;
    final items = await _colisRepository.getPage(nextPage);
    if (!mounted) return;
    setState(() {
      _items.addAll(items);
      _page = nextPage;
      _hasMore = items.length == ColisRepository.pageSize;
      _isLoadingMore = false;
    });
  }

  void _onScroll() {
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 200) _loadNextPage();
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await _authRepository.getProfile();
      if (mounted) setState(() => _fullName = profile['full_name'] as String?);
    } catch (_) {}
  }

  Future<void> _openForm({ColisModel? existing}) async {
    final updated = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ColisFormSheet(existing: existing),
    );
    if (updated == true) _showSyncBadge();
  }

  void _showSyncBadge() async {
    final pending = await SyncService.instance.hasPending();
    if (!mounted) return;
    if (pending) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              Icon(Icons.cloud_off, color: Colors.white, size: 16),
              SizedBox(width: 8),
              Text('Hors-ligne — synchronisation en attente'),
            ],
          ),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 3),
        ),
      );
    }
  }

  Widget _buildList() {
    if (_isInitialLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (_items.isEmpty) {
      return _EmptyState(onAdd: _openForm);
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _loadFirstPage,
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 80),
        // +1 pour le loader en bas si une page supplémentaire est disponible
        itemCount: _items.length + (_hasMore ? 1 : 0),
        itemBuilder: (_, i) {
          if (i == _items.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: CircularProgressIndicator(
                  color: AppColors.primary,
                  strokeWidth: 2,
                ),
              ),
            );
          }
          return ColisCard(
            colis: _items[i],
            onEdit: () => _openForm(existing: _items[i]),
            onDelete: () => _confirmDelete(_items[i]),
          );
        },
      ),
    );
  }

  Future<void> _confirmDelete(ColisModel colis) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Supprimer le colis',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: Text(
          'Supprimer "${colis.trackingNumber}" ?',
          style: const TextStyle(fontSize: 14, color: AppColors.textGrey),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler',
                style: TextStyle(color: AppColors.primary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer',
                style: TextStyle(
                    color: Colors.red, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await _colisRepository.delete(colis.id);
      _showSyncBadge();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.center,
            colors: [Color(0xFFFDE8B0), Colors.white],
            stops: [0.0, 0.50],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // AppBar
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 24, vertical: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Image.asset(
                      'assets/images/logo.png',
                      height: 36,
                      errorBuilder: (_, e, s) => const SizedBox(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.person_outline_rounded,
                          color: AppColors.textDark),
                      tooltip: 'Mon profil',
                      onPressed: () =>
                          Navigator.pushNamed(context, AppRouter.profile),
                    ),
                  ],
                ),
              ),

              // Salutation
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bonjour,',
                      style: TextStyle(
                        fontSize: 18,
                        color: AppColors.textGrey,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _fullName ?? 'Utilisateur',
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: 48,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Section header
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Mes colis',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textDark,
                          ),
                        ),
                        _SyncIndicator(),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),

              // Liste des colis avec infinite scroll
              Expanded(
                child: _buildList(),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openForm,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 3,
        icon: const Icon(Icons.add),
        label: const Text('Nouveau colis',
            style: TextStyle(fontWeight: FontWeight.w600)),
      ),
    );
  }
}

// ── Widgets ────────────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyState({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inventory_2_outlined,
                size: 64, color: AppColors.primary.withValues(alpha: 0.5)),
            const SizedBox(height: 16),
            const Text(
              'Aucun colis pour l\'instant',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Appuyez sur le bouton + pour ajouter votre premier colis.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textGrey,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SyncIndicator extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: SyncService.instance.hasPending(),
      builder: (_, snap) {
        if (snap.data != true) return const SizedBox();
        return Row(
          children: [
            Icon(Icons.cloud_off,
                size: 14, color: Colors.orange.shade700),
            const SizedBox(width: 4),
            Text(
              'Sync en attente',
              style: TextStyle(
                  fontSize: 11, color: Colors.orange.shade700),
            ),
          ],
        );
      },
    );
  }
}
