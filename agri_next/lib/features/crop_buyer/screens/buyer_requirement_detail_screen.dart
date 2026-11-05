import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/buyer_offer_model.dart';
import '../models/buyer_requirement_model.dart';
import '../providers/crop_buyer_provider.dart';
import '../utils/buyer_constants.dart';
import '../widgets/send_offer_dialog.dart';

class BuyerRequirementDetailScreen extends StatefulWidget {
  final BuyerRequirementModel requirement;

  const BuyerRequirementDetailScreen({super.key, required this.requirement});

  @override
  State<BuyerRequirementDetailScreen> createState() =>
      _BuyerRequirementDetailScreenState();
}

class _BuyerRequirementDetailScreenState
    extends State<BuyerRequirementDetailScreen> {
  List<BuyerOfferModel> _offers = [];
  bool _loadingOffers = true;

  @override
  void initState() {
    super.initState();
    _loadOffers();
  }

  Future<void> _loadOffers() async {
    final provider = context.read<CropBuyerProvider>();
    final offers = await provider.getOffersForRequirement(widget.requirement.id);
    if (mounted) {
      setState(() {
        _offers = offers;
        _loadingOffers = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final req = widget.requirement;

    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF090F1B) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Procurement Demand Specs'),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_rounded),
            tooltip: 'Share Requirement',
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Demand link copied to clipboard'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Hero Procurement Badge & Title Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: BuyerConstants.futuristicHeaderGradient,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: BuyerConstants.blueAzure.withValues(alpha: 0.35),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          req.category.toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: req.isUrgent
                              ? const Color(0xFFEF4444)
                              : BuyerConstants.cyanNeon,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          req.timeline,
                          style: TextStyle(
                            color: req.isUrgent
                                ? Colors.white
                                : const Color(0xFF04210D),
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    req.cropName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.4,
                    ),
                  ),
                  if (req.variety.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      req.variety,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Target Rate Bracket',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.75),
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            req.formattedPriceRange,
                            style: const TextStyle(
                              color: BuyerConstants.cyanNeon,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'Volume Demand',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.75),
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            req.formattedQuantity,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // 2. Budget & Payment Summary Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? BuyerConstants.darkCard : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isDark
                      ? BuyerConstants.borderGlow
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Commercial Terms & Budget',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _buildSpecRow(
                    icon: Icons.account_balance_wallet_rounded,
                    label: 'Est. Deal Budget Size',
                    value:
                        '₹${(req.estimatedBudgetMin / 100000).toStringAsFixed(1)}L - ₹${(req.estimatedBudgetMax / 100000).toStringAsFixed(1)} Lakhs',
                    isDark: isDark,
                    highlight: true,
                  ),
                  _buildSpecRow(
                    icon: Icons.payments_rounded,
                    label: 'Payment Terms',
                    value: req.paymentTerms,
                    isDark: isDark,
                  ),
                  _buildSpecRow(
                    icon: Icons.verified_outlined,
                    label: 'Quality Standard',
                    value: req.qualityGrade,
                    isDark: isDark,
                  ),
                  _buildSpecRow(
                    icon: Icons.eco_rounded,
                    label: 'Organic Preference',
                    value: req.isOrganicOnly
                        ? '100% Certified Organic Only'
                        : 'Conventional or Organic Accepted',
                    isDark: isDark,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 3. Logistics & Delivery Hub Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? BuyerConstants.darkCard : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isDark
                      ? BuyerConstants.borderGlow
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Logistics & Unloading Hub',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _buildSpecRow(
                    icon: Icons.location_on_rounded,
                    label: 'Delivery Destination',
                    value: req.displayLocation,
                    isDark: isDark,
                  ),
                  if (req.deliveryLocation.isNotEmpty)
                    _buildSpecRow(
                      icon: Icons.warehouse_rounded,
                      label: 'Unloading Point / Warehouse',
                      value: req.deliveryLocation,
                      isDark: isDark,
                    ),
                  _buildSpecRow(
                    icon: Icons.schedule_rounded,
                    label: 'Procurement Window',
                    value: req.timeline,
                    isDark: isDark,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 4. Description / QC Guidelines
            if (req.description.isNotEmpty) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? BuyerConstants.darkCard : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isDark
                        ? BuyerConstants.borderGlow
                        : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Buyer Specifications & Quality Notes',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      req.description,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.5,
                        color: isDark
                            ? const Color(0xFFCBD5E1)
                            : const Color(0xFF334155),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // 5. Buyer Organization Profile Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? BuyerConstants.darkCard : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isDark
                      ? BuyerConstants.borderGlow
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Buyer Entity Profile',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: BuyerConstants.blueAzure
                            .withValues(alpha: 0.15),
                        backgroundImage: req.buyerImage != null
                            ? NetworkImage(req.buyerImage!)
                            : null,
                        child: req.buyerImage == null
                            ? const Icon(Icons.business_rounded,
                                size: 26, color: BuyerConstants.blueAzure)
                            : null,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    req.buyerOrganization.isNotEmpty
                                        ? req.buyerOrganization
                                        : req.buyerName,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                if (req.verified) ...[
                                  const SizedBox(width: 5),
                                  const Icon(Icons.verified_rounded,
                                      color: Color(0xFF0284C7), size: 18),
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Authorized Procurement Representative: ${req.buyerName}',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                    'Connecting with ${req.buyerPhone.isNotEmpty ? req.buyerPhone : "+91 98765 43210"}'),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          icon: const Icon(Icons.phone_in_talk_rounded, size: 18),
                          label: const Text('Call Desk'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                    'Opening chat inquiry with ${req.buyerName}'),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          icon: const Icon(Icons.chat_bubble_outline_rounded,
                              size: 18),
                          label: const Text('Chat'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // 6. Active Farmer Offers / Bids Section
            Text(
              'Received Quotations (${_offers.length})',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 10),
            if (_loadingOffers)
              const Center(child: CircularProgressIndicator())
            else if (_offers.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: isDark ? BuyerConstants.darkCard : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark
                        ? BuyerConstants.borderGlow
                        : const Color(0xFFE2E8F0),
                  ),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.inventory_2_outlined,
                        size: 38, color: Colors.grey),
                    SizedBox(height: 8),
                    Text(
                      'No quotes submitted yet',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Be the first farmer / supplier to submit a quotation offer!',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              )
            else
              Column(
                children: _offers.map((offer) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark ? BuyerConstants.darkCard : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark
                            ? BuyerConstants.borderGlow
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              offer.farmerName,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13.5,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: offer.isAccepted
                                    ? BuyerConstants.successGreen
                                        .withValues(alpha: 0.15)
                                    : BuyerConstants.cyanNeon
                                        .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                offer.statusBadgeText,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: offer.isAccepted
                                      ? BuyerConstants.successGreen
                                      : BuyerConstants.cyanNeon,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Offer: ${offer.formattedPrice}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: BuyerConstants.blueAzure,
                              ),
                            ),
                            Text(
                              'Qty: ${offer.formattedQuantity}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        if (offer.notes.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            '"${offer.notes}"',
                            style: const TextStyle(
                              fontSize: 12,
                              fontStyle: FontStyle.italic,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }).toList(),
              ),
            const SizedBox(height: 90), // Space for bottom action bar
          ],
        ),
      ),
      bottomSheet: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? BuyerConstants.deepNavy : Colors.white,
          border: Border(
            top: BorderSide(
              color: isDark
                  ? BuyerConstants.borderGlow
                  : const Color(0xFFE2E8F0),
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 10,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton.icon(
            onPressed: () async {
              final result = await SendOfferDialog.show(
                context,
                requirement: req,
              );
              if (result == true) {
                _loadOffers();
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: BuyerConstants.cyanNeon,
              foregroundColor: const Color(0xFF04210D),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 4,
            ),
            icon: const Icon(Icons.send_rounded, size: 20),
            label: const Text(
              'Submit My Crop Quotation',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSpecRow({
    required IconData icon,
    required String label,
    required String value,
    required bool isDark,
    bool highlight = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 19,
            color: highlight
                ? BuyerConstants.cyanNeon
                : isDark
                    ? const Color(0xFF94A3B8)
                    : const Color(0xFF64748B),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: highlight ? FontWeight.bold : FontWeight.w600,
                    color: highlight
                        ? (isDark ? BuyerConstants.cyanNeon : BuyerConstants.blueAzure)
                        : (isDark ? Colors.white : const Color(0xFF0F172A)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
