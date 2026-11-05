import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/buyer_requirement_model.dart';
import '../providers/crop_buyer_provider.dart';
import '../utils/buyer_constants.dart';

class SendOfferDialog extends StatefulWidget {
  final BuyerRequirementModel requirement;

  const SendOfferDialog({super.key, required this.requirement});

  static Future<bool?> show(
    BuildContext context, {
    required BuyerRequirementModel requirement,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SendOfferDialog(requirement: requirement),
    );
  }

  @override
  State<SendOfferDialog> createState() => _SendOfferDialogState();
}

class _SendOfferDialogState extends State<SendOfferDialog> {
  final _formKey = GlobalKey<FormState>();
  final _priceCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  double _totalCalculated = 0.0;

  @override
  void initState() {
    super.initState();
    final req = widget.requirement;
    // Default suggested values from requirement
    _priceCtrl.text = req.priceMax > 0
        ? req.priceMax.toStringAsFixed(0)
        : req.priceMin.toStringAsFixed(0);
    _qtyCtrl.text = req.quantity.toStringAsFixed(0);
    _calculateTotal();
  }

  @override
  void dispose() {
    _priceCtrl.dispose();
    _qtyCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _locationCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _calculateTotal() {
    final p = double.tryParse(_priceCtrl.text.trim()) ?? 0.0;
    final q = double.tryParse(_qtyCtrl.text.trim()) ?? 0.0;
    setState(() {
      _totalCalculated = p * q;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final provider = context.read<CropBuyerProvider>();
    final double offeredPrice = double.parse(_priceCtrl.text.trim());
    final double offeredQty = double.parse(_qtyCtrl.text.trim());

    final success = await provider.submitOffer(
      requirementId: widget.requirement.id,
      farmerName: _nameCtrl.text.trim().isNotEmpty
          ? _nameCtrl.text.trim()
          : 'Registered Kisan Producer',
      farmerPhone: _phoneCtrl.text.trim().isNotEmpty
          ? _phoneCtrl.text.trim()
          : '+91 98765 43210',
      farmerLocation: _locationCtrl.text.trim(),
      offeredPrice: offeredPrice,
      offeredQuantity: offeredQty,
      priceUnit: widget.requirement.priceUnit,
      notes: _notesCtrl.text.trim(),
    );

    if (mounted && success) {
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded,
                  color: BuyerConstants.cyanNeon),
              const SizedBox(width: 8),
              Text(
                'Quotation offer sent directly to ${widget.requirement.buyerName}!',
              ),
            ],
          ),
          backgroundColor: BuyerConstants.deepNavy,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final req = widget.requirement;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
      decoration: BoxDecoration(
        color: isDark ? BuyerConstants.deepNavy : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 25,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        children: [
          // Drag Handle
          const SizedBox(height: 12),
          Container(
            width: 44,
            height: 4.5,
            decoration: BoxDecoration(
              color: isDark ? Colors.white24 : Colors.black12,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(height: 14),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: BuyerConstants.cyanNeon.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.handshake_rounded,
                        color: BuyerConstants.cyanNeon,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Send Quotation Offer',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          'To: ${req.buyerName}',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Form Body
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Requirement Target Snapshot Card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isDark
                            ? BuyerConstants.darkCard
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isDark
                              ? BuyerConstants.borderGlow
                              : const Color(0xFFCBD5E1),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  req.cropName,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Demand: ${req.formattedQuantity} • Target: ${req.formattedPriceRange}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark
                                        ? const Color(0xFF94A3B8)
                                        : const Color(0xFF475569),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: BuyerConstants.cyanNeon
                                  .withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              req.qualityGrade,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: BuyerConstants.cyanNeon,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Quoted Price & Quantity
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _priceCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText:
                                  'Your Offer Price (₹ / ${req.priceUnit}) *',
                              hintText: 'e.g. 4150',
                              filled: true,
                              fillColor: isDark
                                  ? BuyerConstants.darkCard
                                  : const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onChanged: (_) => _calculateTotal(),
                            validator: (val) {
                              if (val == null || val.trim().isEmpty) {
                                return 'Required';
                              }
                              if (double.tryParse(val) == null ||
                                  double.parse(val) <= 0) {
                                return 'Invalid';
                              }
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _qtyCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Supply Qty (${req.priceUnit}) *',
                              hintText: 'e.g. 500',
                              filled: true,
                              fillColor: isDark
                                  ? BuyerConstants.darkCard
                                  : const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onChanged: (_) => _calculateTotal(),
                            validator: (val) {
                              if (val == null || val.trim().isEmpty) {
                                return 'Required';
                              }
                              if (double.tryParse(val) == null ||
                                  double.parse(val) <= 0) {
                                return 'Invalid';
                              }
                              return null;
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Calculated Total Value Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: BuyerConstants.cyanNeon.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color:
                              BuyerConstants.cyanNeon.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Estimated Total Deal Value:',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '₹${_totalCalculated.toStringAsFixed(0)}',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: BuyerConstants.cyanNeon,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Farmer / Supplier Details
                    TextFormField(
                      controller: _nameCtrl,
                      decoration: InputDecoration(
                        labelText: 'Your Name / Farm / FPO Name *',
                        hintText: 'e.g. Gurpreet Singh / Kisan FPO',
                        filled: true,
                        fillColor: isDark
                            ? BuyerConstants.darkCard
                            : const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      validator: (v) =>
                          v == null || v.trim().isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: 'Contact Phone / WhatsApp *',
                        hintText: 'e.g. +91 98123 45678',
                        filled: true,
                        fillColor: isDark
                            ? BuyerConstants.darkCard
                            : const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      validator: (v) =>
                          v == null || v.trim().isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: _locationCtrl,
                      decoration: InputDecoration(
                        labelText: 'Your Dispatch Location (District, State)',
                        hintText: 'e.g. Karnal, Haryana',
                        filled: true,
                        fillColor: isDark
                            ? BuyerConstants.darkCard
                            : const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: _notesCtrl,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: 'Remarks / Quality Specs / Delivery Note',
                        hintText:
                            'e.g. Ready stock with moisture < 12%, dispatch via 20-tonne truck.',
                        filled: true,
                        fillColor: isDark
                            ? BuyerConstants.darkCard
                            : const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),

          // Submit Offer Button
          Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              10,
              20,
              14 + MediaQuery.of(context).viewInsets.bottom,
            ),
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                onPressed: _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: BuyerConstants.cyanNeon,
                  foregroundColor: const Color(0xFF04210D),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 5,
                ),
                icon: const Icon(Icons.send_rounded, size: 20),
                label: const Text(
                  'Submit Direct Quotation',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
