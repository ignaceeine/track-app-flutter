import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/data/auth_repository.dart';

class ProfileEditPage extends StatefulWidget {
  const ProfileEditPage({super.key});

  @override
  State<ProfileEditPage> createState() => _ProfileEditPageState();
}

class _ProfileEditPageState extends State<ProfileEditPage> {
  final _repository = AuthRepository();
  bool _isLoading = true;
  bool _isSaving = false;
  bool _hasChanges = false;

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();

  List<dynamic> _rawCountries = [];
  List<String> _countryNames = [];
  List<String> _stateNames = [];
  String? _selectedCountry;
  String? _selectedRegion;

  Map<String, dynamic>? _original;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    await Future.wait([_loadCountries(), _loadProfile()]);
  }

  Future<void> _loadCountries() async {
    final json = await rootBundle.loadString(
      'packages/country_state_city_picker/lib/assets/country.json',
    );
    final data = jsonDecode(json) as List;
    if (!mounted) return;
    setState(() {
      _rawCountries = data;
      _countryNames = data.map((e) => e['name'] as String).toList();
    });
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await _repository.getProfile();
      if (!mounted) return;

      final country = profile['country'] as String? ?? '';
      final region = profile['region'] as String? ?? '';

      _original = profile;
      _nameController.text = profile['full_name'] as String? ?? '';
      _phoneController.text = profile['phone'] as String? ?? '';
      _addressController.text = profile['address'] as String? ?? '';

      // Pré-sélection pays + région
      String? selectedCountry;
      String? selectedRegion;
      List<String> states = [];

      if (_rawCountries.isNotEmpty && country.isNotEmpty) {
        final entry = _rawCountries.cast<Map>().where((e) => e['name'] == country).firstOrNull;
        if (entry != null) {
          selectedCountry = country;
          states = (entry['state'] as List).map((s) => s['name'] as String).toList();
          if (states.contains(region)) selectedRegion = region;
        }
      }

      setState(() {
        _selectedCountry = selectedCountry;
        _selectedRegion = selectedRegion;
        _stateNames = states;
        _isLoading = false;
      });

      // Écouter les changements dans les controllers
      _nameController.addListener(_onChanged);
      _phoneController.addListener(_onChanged);
      _addressController.addListener(_onChanged);
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onChanged() {
    if (!_hasChanges) setState(() => _hasChanges = true);
  }

  void _onCountryChanged(String? value) {
    if (value == null) return;
    final entry = _rawCountries.firstWhere((e) => e['name'] == value);
    final states = (entry['state'] as List).map((s) => s['name'] as String).toList();
    setState(() {
      _selectedCountry = value;
      _selectedRegion = null;
      _stateNames = states;
      _hasChanges = true;
    });
  }

  void _onRegionChanged(String? value) {
    if (value == null) return;
    setState(() {
      _selectedRegion = value;
      _hasChanges = true;
    });
  }

  Future<bool> _confirmDiscard() async {
    if (!_hasChanges) return true;
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Modifications non enregistrées',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: const Text(
            'Voulez-vous abandonner les modifications ?',
            style: TextStyle(fontSize: 14, color: AppColors.textGrey)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Continuer', style: TextStyle(color: AppColors.primary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Abandonner',
                style: TextStyle(color: Colors.red, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _save() async {
    final data = {
      'full_name': _nameController.text.trim(),
      'phone': _phoneController.text.trim(),
      'address': _addressController.text.trim(),
      'country': _selectedCountry ?? _original?['country'] ?? '',
      'region': _selectedRegion ?? _original?['region'] ?? '',
    };

    setState(() => _isSaving = true);
    try {
      await _repository.updateProfile(data);
      if (!mounted) return;
      Navigator.pop(context, true); // retourne true → profil à recharger
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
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
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _confirmDiscard()) nav.pop(false);
      },
      child: Scaffold(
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
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_ios_new_rounded,
                            color: AppColors.textDark, size: 20),
                        onPressed: () async {
                          final nav = Navigator.of(context);
                          if (await _confirmDiscard()) nav.pop(false);
                        },
                      ),
                      const Expanded(
                        child: Text(
                          'Modifier le profil',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textDark,
                          ),
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                ),

                Expanded(
                  child: _isLoading
                      ? const Center(
                          child: CircularProgressIndicator(color: AppColors.primary))
                      : SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 8),

                              _SectionLabel('Informations personnelles'),
                              const SizedBox(height: 12),
                              _Field(
                                icon: Icons.person_outline,
                                label: 'Nom complet',
                                controller: _nameController,
                                keyboardType: TextInputType.name,
                              ),
                              const SizedBox(height: 14),
                              _Field(
                                icon: Icons.phone_outlined,
                                label: 'Téléphone',
                                controller: _phoneController,
                                keyboardType: TextInputType.phone,
                              ),

                              const SizedBox(height: 28),
                              _SectionLabel('Localisation'),
                              const SizedBox(height: 12),
                              _Field(
                                icon: Icons.location_on_outlined,
                                label: 'Adresse',
                                controller: _addressController,
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Expanded(
                                    child: _Dropdown(
                                      icon: Icons.flag_outlined,
                                      hint: 'Pays',
                                      value: _selectedCountry,
                                      items: _countryNames,
                                      onChanged: _onCountryChanged,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _Dropdown(
                                      icon: Icons.map_outlined,
                                      hint: 'Région',
                                      value: _selectedRegion,
                                      items: _stateNames,
                                      onChanged: _onRegionChanged,
                                      enabled: _selectedCountry != null,
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 36),

                              // Bouton principal
                              SizedBox(
                                width: double.infinity,
                                height: 54,
                                child: ElevatedButton(
                                  onPressed: _isSaving || !_hasChanges ? null : _save,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: Colors.white,
                                    disabledBackgroundColor: const Color(0xFFE0E0E0),
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(30)),
                                  ),
                                  child: _isSaving
                                      ? const SizedBox(
                                          width: 22, height: 22,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2, color: Colors.white))
                                      : const Text('Enregistrer les modifications',
                                          style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600)),
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Widgets ────────────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.textGrey,
        letterSpacing: 0.5,
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.icon,
    required this.label,
    required this.controller,
    this.keyboardType,
  });

  final IconData icon;
  final String label;
  final TextEditingController controller;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      style: const TextStyle(fontSize: 14, color: AppColors.textDark),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(fontSize: 13, color: AppColors.textGrey),
        prefixIcon: Icon(icon, color: AppColors.primary, size: 18),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
      ),
    );
  }
}

class _Dropdown extends StatelessWidget {
  const _Dropdown({
    required this.icon,
    required this.hint,
    required this.value,
    required this.items,
    required this.onChanged,
    this.enabled = true,
  });

  final IconData icon;
  final String hint;
  final String? value;
  final List<String> items;
  final ValueChanged<String?> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFFE0E0E0)),
        borderRadius: BorderRadius.circular(14),
        color: enabled ? Colors.white : const Color(0xFFF5F5F5),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.primary, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                value: value,
                hint: Text(hint,
                    style: const TextStyle(fontSize: 13, color: AppColors.textGrey)),
                dropdownColor: Colors.white,
                style: const TextStyle(fontSize: 13, color: AppColors.textDark),
                items: items
                    .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                    .toList(),
                onChanged: enabled ? onChanged : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
