import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../app/router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/auth_repository.dart';
import '../widgets/auth_text_field.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  final _repository = AuthRepository();

  String _country = '';
  String _region = '';
  String _loginMethod = 'email';
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _acceptTerms = false;
  bool _isLoading = false;
  bool _locationError = false;

  List<dynamic> _rawCountries = [];
  List<String> _countryNames = [];
  List<String> _stateNames = [];

  @override
  void initState() {
    super.initState();
    _loadCountries();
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

  void _onCountryChanged(String? value) {
    if (value == null) return;
    final entry = _rawCountries.firstWhere((e) => e['name'] == value);
    final states = (entry['state'] as List)
        .map((s) => s['name'] as String)
        .toList();
    setState(() {
      _country = value;
      _region = '';
      _stateNames = states;
      _locationError = false;
    });
  }

  void _onStateChanged(String? value) {
    if (value == null) return;
    setState(() {
      _region = value;
      _locationError = false;
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // Validation du formulaire
    if (!_formKey.currentState!.validate()) return;

    // Validation pays / région
    final locationInvalid = _country.isEmpty ||
        _country == 'Choose Country' ||
        _region.isEmpty ||
        _region == 'Choose State';
    if (locationInvalid) {
      setState(() => _locationError = true);
      return;
    }
    setState(() => _locationError = false);

    if (!_acceptTerms) {
      _showDialog(
        titre: 'Conditions requises',
        message: "Veuillez accepter les conditions d'utilisation.",
        success: false,
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      await _repository.register(
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        phone: _phoneController.text.trim(),
        address: _addressController.text.trim(),
        country: _country,
        region: _region,
        password: _passwordController.text,
        loginMethod: _loginMethod,
      );
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, AppRouter.login);
    } catch (e) {
      if (!mounted) return;
      _showDialog(
        titre: 'Erreur',
        message: e.toString().replaceFirst('Exception: ', ''),
        success: false,
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showDialog({
    required String titre,
    required String message,
    required bool success,
  }) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Row(
          children: [
            Icon(
              success ? Icons.check_circle : Icons.error,
              color: success ? Colors.green : Colors.red,
            ),
            const SizedBox(width: 8),
            Text(titre),
          ],
        ),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Widget _buildDropdown({
    required String hint,
    required String? value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
    bool hasError = false,
    bool enabled = true,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        border: Border.all(
          color: hasError ? Colors.red : const Color(0xFFE0E0E0),
        ),
        borderRadius: BorderRadius.circular(14),
        color: enabled ? Colors.white : const Color(0xFFF5F5F5),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          value: value,
          hint: Text(hint,
              style: const TextStyle(fontSize: 14, color: AppColors.textGrey)),
          dropdownColor: Colors.white,
          style: const TextStyle(fontSize: 14, color: AppColors.textDark),
          items: items
              .map((e) => DropdownMenuItem(value: e, child: Text(e)))
              .toList(),
          onChanged: enabled ? onChanged : null,
        ),
      ),
    );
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
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 40),

                    // Titre
                    const Text(
                      'Inscription',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Veuillez saisir vos informations\npour créer votre compte',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: AppColors.textGrey),
                    ),
                    const SizedBox(height: 28),

                    // Nom complet
                    AuthTextField(
                      controller: _nameController,
                      hintText: 'Nom Complet',
                      prefixIcon: Icons.person_outline,
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Le nom est obligatoire'
                          : null,
                    ),
                    const SizedBox(height: 14),

                    // Email
                    AuthTextField(
                      controller: _emailController,
                      hintText: 'Adresse Email',
                      prefixIcon: Icons.email_outlined,
                      keyboardType: TextInputType.emailAddress,
                      suffixIcon: _MethodCheckbox(
                        checked: _loginMethod == 'email',
                        onTap: () => setState(() => _loginMethod = 'email'),
                      ),
                      validator: (v) {
                        if (_loginMethod == 'email' &&
                            (v == null || v.trim().isEmpty)) {
                          return "L'email est obligatoire";
                        }
                        if (v != null &&
                            v.isNotEmpty &&
                            !RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(v)) {
                          return 'Adresse email invalide';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),

                    // Téléphone
                    AuthTextField(
                      controller: _phoneController,
                      hintText: 'Numéro de Téléphone',
                      prefixIcon: Icons.phone_outlined,
                      keyboardType: TextInputType.phone,
                      suffixIcon: _MethodCheckbox(
                        checked: _loginMethod == 'telephone',
                        onTap: () =>
                            setState(() => _loginMethod = 'telephone'),
                      ),
                      validator: (v) =>
                          (_loginMethod == 'telephone' &&
                                  (v == null || v.trim().isEmpty))
                              ? 'Le numéro est obligatoire'
                              : null,
                    ),
                    const SizedBox(height: 14),

                    // Pays + Région sur la même ligne
                    Row(
                      children: [
                        Expanded(
                          child: _buildDropdown(
                            hint: 'Pays',
                            value: _country.isEmpty ? null : _country,
                            items: _countryNames,
                            onChanged: _onCountryChanged,
                            hasError: _locationError && _country.isEmpty,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildDropdown(
                            hint: 'Région',
                            value: _region.isEmpty ? null : _region,
                            items: _stateNames,
                            onChanged: _onStateChanged,
                            hasError: _locationError && _country.isNotEmpty && _region.isEmpty,
                            enabled: _country.isNotEmpty,
                          ),
                        ),
                      ],
                    ),
                    if (_locationError)
                      const Padding(
                        padding: EdgeInsets.only(top: 6, left: 14),
                        child: Text(
                          'Veuillez sélectionner un pays et une région',
                          style: TextStyle(fontSize: 12, color: Colors.red),
                        ),
                      ),
                    const SizedBox(height: 14),

                    // Adresse
                    AuthTextField(
                      controller: _addressController,
                      hintText: 'Adresse',
                      prefixIcon: Icons.location_on_outlined,
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? "L'adresse est obligatoire"
                          : null,
                    ),
                    const SizedBox(height: 14),

                    // Nouveau mot de passe
                    AuthTextField(
                      controller: _passwordController,
                      hintText: 'Nouveau Mot de passe',
                      prefixIcon: Icons.lock_outline,
                      obscureText: _obscurePassword,
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          color: AppColors.textGrey,
                          size: 20,
                        ),
                        onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword),
                      ),
                      validator: (v) {
                        if (v == null || v.isEmpty) {
                          return 'Le mot de passe est obligatoire';
                        }
                        if (v.length < 8) return '8 caractères minimum';
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),

                    // Confirmer mot de passe
                    AuthTextField(
                      controller: _confirmPasswordController,
                      hintText: 'Confirmer le Mot de passe',
                      prefixIcon: Icons.lock_outline,
                      obscureText: _obscureConfirm,
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureConfirm
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          color: AppColors.textGrey,
                          size: 20,
                        ),
                        onPressed: () => setState(
                            () => _obscureConfirm = !_obscureConfirm),
                      ),
                      validator: (v) {
                        if (v != _passwordController.text) {
                          return 'Les mots de passe ne correspondent pas';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),

                    // Conditions d'utilisation
                    _TermsRow(
                      accepted: _acceptTerms,
                      onChanged: (v) => setState(() => _acceptTerms = v),
                    ),
                    const SizedBox(height: 28),

                    // Bouton Créer un Compte
                    SizedBox(
                      height: 54,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                        ),
                        child: _isLoading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                'Créer un Compte',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Lien connexion
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'Déjà un compte ? ',
                          style:
                              TextStyle(fontSize: 13, color: AppColors.textGrey),
                        ),
                        GestureDetector(
                          onTap: () => Navigator.pushReplacementNamed(
                              context, AppRouter.login),
                          child: const Text(
                            'Se connecter',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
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

// ── Widgets privés ────────────────────────────────────────────────────────────

class _MethodCheckbox extends StatelessWidget {
  const _MethodCheckbox({required this.checked, required this.onTap});

  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: checked ? AppColors.primary : const Color(0xFFCCCCCC),
              width: 2,
            ),
            color: checked ? AppColors.primary : Colors.transparent,
          ),
          child: checked
              ? const Icon(Icons.check, size: 12, color: Colors.white)
              : null,
        ),
      ),
    );
  }
}

class _TermsRow extends StatelessWidget {
  const _TermsRow({required this.accepted, required this.onChanged});

  final bool accepted;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () => onChanged(!accepted),
          child: Container(
            margin: const EdgeInsets.only(top: 2),
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: accepted ? AppColors.primary : const Color(0xFFCCCCCC),
                width: 2,
              ),
              color: accepted ? AppColors.primary : Colors.transparent,
            ),
            child: accepted
                ? const Icon(Icons.check, size: 12, color: Colors.white)
                : null,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: const TextStyle(
                  fontSize: 13, color: AppColors.textGrey, height: 1.4),
              children: [
                const TextSpan(text: "J'accepte les "),
                WidgetSpan(
                  child: GestureDetector(
                    onTap: () {},
                    child: const Text(
                      "Conditions d'Utilisation",
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.primary,
                        fontWeight: FontWeight.w500,
                        decoration: TextDecoration.underline,
                        decorationColor: AppColors.primary,
                      ),
                    ),
                  ),
                ),
                const TextSpan(text: ' et la '),
                WidgetSpan(
                  child: GestureDetector(
                    onTap: () {},
                    child: const Text(
                      'Politique de Confidentialité',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.primary,
                        fontWeight: FontWeight.w500,
                        decoration: TextDecoration.underline,
                        decorationColor: AppColors.primary,
                      ),
                    ),
                  ),
                ),
                const TextSpan(text: ' de TranspoX'),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
