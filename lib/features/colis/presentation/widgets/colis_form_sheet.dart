import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/colis_model.dart';
import '../../data/colis_repository.dart';

const _shippingModes = ['Standard', 'Express', 'Maritime', 'Aérien'];

class ColisFormSheet extends StatefulWidget {
  /// null → création, non-null → modification
  final ColisModel? existing;

  const ColisFormSheet({super.key, this.existing});

  @override
  State<ColisFormSheet> createState() => _ColisFormSheetState();
}

class _ColisFormSheetState extends State<ColisFormSheet> {
  final _repository = ColisRepository();
  final _trackingController = TextEditingController();
  final _weightController = TextEditingController();
  String? _shippingMode;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    if (_isEdit) {
      _trackingController.text = widget.existing!.trackingNumber;
      _weightController.text = widget.existing!.weight.toString();
      _shippingMode = widget.existing!.shippingMode;
    }
  }

  @override
  void dispose() {
    _trackingController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final tracking = _trackingController.text.trim();
    final weightText = _weightController.text.trim();
    final mode = _shippingMode;

    if (tracking.isEmpty || weightText.isEmpty || mode == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez remplir tous les champs.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final weight = double.tryParse(weightText.replaceAll(',', '.'));
    if (weight == null || weight <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Poids invalide.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      if (_isEdit) {
        await _repository.update(widget.existing!.id, {
          'tracking_number': tracking,
          'shipping_mode': mode,
          'weight': weight,
        });
      } else {
        await _repository.add(
          trackingNumber: tracking,
          shippingMode: mode,
          weight: weight,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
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
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Titre + handle
          Center(
            child: Container(
              width: 40, height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFE0E0E0),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            _isEdit ? 'Modifier le colis' : 'Ajouter un colis',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.textDark,
            ),
          ),
          const SizedBox(height: 20),

          // Numéro de tracking
          _buildField(
            controller: _trackingController,
            icon: Icons.qr_code_outlined,
            label: 'Numéro de tracking',
            hint: 'ex. TRK123456789',
          ),
          const SizedBox(height: 14),

          // Mode d'expédition
          _buildModeDropdown(),
          const SizedBox(height: 14),

          // Poids
          _buildField(
            controller: _weightController,
            icon: Icons.scale_outlined,
            label: 'Poids (kg)',
            hint: 'ex. 2.5',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 28),

          // Bouton
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: _saving ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFFE0E0E0),
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30)),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 22, height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : Text(
                      _isEdit ? 'Enregistrer' : 'Ajouter',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required IconData icon,
    required String label,
    String? hint,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      style: const TextStyle(fontSize: 14, color: AppColors.textDark),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: const TextStyle(fontSize: 13, color: AppColors.textGrey),
        hintStyle: const TextStyle(fontSize: 13, color: Color(0xFFBDBDBD)),
        prefixIcon: Icon(icon, color: AppColors.primary, size: 18),
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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

  Widget _buildModeDropdown() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFFE0E0E0)),
        borderRadius: BorderRadius.circular(14),
        color: Colors.white,
      ),
      child: Row(
        children: [
          const Icon(Icons.local_shipping_outlined,
              color: AppColors.primary, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                value: _shippingMode,
                hint: const Text('Mode d\'expédition',
                    style: TextStyle(fontSize: 13, color: AppColors.textGrey)),
                dropdownColor: Colors.white,
                style: const TextStyle(
                    fontSize: 13, color: AppColors.textDark),
                items: _shippingModes
                    .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                    .toList(),
                onChanged: (v) => setState(() => _shippingMode = v),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
