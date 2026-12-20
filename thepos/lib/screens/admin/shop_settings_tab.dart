// File: lib/screens/admin/shop_settings_tab.dart
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/database_service.dart';

class ShopSettingsTab extends StatefulWidget {
  const ShopSettingsTab({super.key});

  @override
  State<ShopSettingsTab> createState() => _ShopSettingsTabState();
}

class _ShopSettingsTabState extends State<ShopSettingsTab> {
  final CDSEngine _cds = CDSEngine.instance;

  final TextEditingController _shopNameCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _addressCtrl = TextEditingController();
  final TextEditingController _upiCtrl = TextEditingController();

  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final settings = await _cds.getShopSettings();
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;

      _shopNameCtrl.text = (settings['shop_name'] ?? '').toString();
      _phoneCtrl.text = (settings['phone'] ?? '').toString();
      _addressCtrl.text = (settings['address'] ?? '').toString();
      _upiCtrl.text =
          (prefs.getString('shop_upi_id') ?? settings['upi_id'] ?? '')
              .toString();
    } catch (e) {
      debugPrint('Load Shop Settings Error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveSettings() async {
    if (_isSaving) return;
    final shopName = _shopNameCtrl.text.trim();
    if (shopName.isEmpty) {
      _showToast('Shop Name khali nahi hona chahiye', color: Colors.orange);
      return;
    }

    setState(() => _isSaving = true);
    try {
      final phone = _phoneCtrl.text.trim();
      final address = _addressCtrl.text.trim();
      final upi = _upiCtrl.text.trim();

      final existing = await _cds.client
          .from('shop_settings')
          .select('id')
          .limit(1)
          .maybeSingle();

      final Map<String, dynamic> payload = {
        'shop_name': shopName,
        'phone': phone,
        'address': address,
      };

      if (existing != null && existing['id'] != null) {
        await _cds.client
            .from('shop_settings')
            .update(payload)
            .eq('id', existing['id']);
      } else {
        await _cds.client.from('shop_settings').insert(payload);
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('shop_upi_id', upi);

      if (!mounted) return;
      _showToast('Shop settings saved ✅', color: const Color(0xFF05CD99));
    } catch (e) {
      _showToast('Save error: $e', color: Colors.red);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showToast(String msg, {Color color = const Color(0xFF1E293B)}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  void dispose() {
    _shopNameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _upiCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Shop & Receipt Settings',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w900,
            color: Color(0xFF1E293B),
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Details shown on thermal bills and UPI QR checkout',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Color(0xFF64748B),
          ),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            children: [
              TextField(
                controller: _shopNameCtrl,
                decoration: InputDecoration(
                  labelText: 'Shop / Outlet Name',
                  prefixIcon: const Icon(
                    Icons.storefront_rounded,
                    color: Color(0xFF4318FF),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'Contact Number',
                  prefixIcon: const Icon(
                    Icons.phone_rounded,
                    color: Color(0xFF4318FF),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _addressCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Address (Printed on Bill)',
                  prefixIcon: const Icon(
                    Icons.location_on_outlined,
                    color: Color(0xFF4318FF),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _upiCtrl,
                decoration: InputDecoration(
                  labelText: 'UPI ID (for Payment & Bill QR)',
                  hintText: 'e.g. shopname@okaxis',
                  prefixIcon: const Icon(
                    Icons.qr_code_2_rounded,
                    color: Color(0xFF05CD99),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _isSaving ? null : _saveSettings,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.save_rounded, color: Colors.white),
                  label: Text(
                    _isSaving ? 'SAVING...' : 'SAVE SETTINGS',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                      letterSpacing: 0.6,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF4318FF),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}