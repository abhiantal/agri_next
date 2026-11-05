import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../services/crop_selling_service.dart';

class CropImagePickerWidget extends StatefulWidget {
  final String? initialImageUrl;
  final ValueChanged<String> onImageSelected;

  const CropImagePickerWidget({
    super.key,
    this.initialImageUrl,
    required this.onImageSelected,
  });

  @override
  State<CropImagePickerWidget> createState() => _CropImagePickerWidgetState();
}

class _CropImagePickerWidgetState extends State<CropImagePickerWidget> {
  late String _selectedUrl;
  final TextEditingController _customUrlController = TextEditingController();
  bool _showCustomInput = false;

  @override
  void initState() {
    super.initState();
    _selectedUrl = widget.initialImageUrl ??
        CropSellingService.popularCropPresets.first.imageUrl;
    _customUrlController.text = _selectedUrl;
  }

  @override
  void dispose() {
    _customUrlController.dispose();
    super.dispose();
  }

  void _selectUrl(String url) {
    setState(() {
      _selectedUrl = url;
      _customUrlController.text = url;
    });
    widget.onImageSelected(url);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Preview Header & Image Frame
        Container(
          height: 180,
          width: double.infinity,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF142419) : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? AppTheme.emeraldAccent.withValues(alpha: 0.5)
                  : AppTheme.primaryGreen.withValues(alpha: 0.4),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: (isDark
                        ? AppTheme.emeraldAccent
                        : AppTheme.primaryGreen)
                    .withValues(alpha: 0.15),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Stack(
              children: [
                Positioned.fill(
                  child: CachedNetworkImage(
                    imageUrl: _selectedUrl,
                    fit: BoxFit.cover,
                    placeholder: (context, url) => Container(
                      color: isDark
                          ? const Color(0xFF131D16)
                          : const Color(0xFFE2E8F0),
                      child: const Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.emeraldAccent,
                        ),
                      ),
                    ),
                    errorWidget: (context, url, error) => Container(
                      color: isDark
                          ? const Color(0xFF131D16)
                          : const Color(0xFFE2E8F0),
                      child: const Center(
                        child: Icon(Icons.broken_image_rounded,
                            size: 40, color: Colors.grey),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 10,
                  right: 10,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle_rounded,
                            color: AppTheme.emeraldAccent, size: 14),
                        SizedBox(width: 4),
                        Text(
                          'Selected Visual',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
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

        const SizedBox(height: 12),

        // Quick Preset Selector
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'QUICK CROP PHOTO PRESETS',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: isDark
                    ? const Color(0xFF94A3B8)
                    : const Color(0xFF64748B),
              ),
            ),
            GestureDetector(
              onTap: () => setState(() => _showCustomInput = !_showCustomInput),
              child: Text(
                _showCustomInput ? 'Hide URL' : 'Custom Image URL',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: isDark
                      ? AppTheme.emeraldAccent
                      : AppTheme.primaryGreen,
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 8),

        // Horizontal Carousel of Presets
        SizedBox(
          height: 72,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: CropSellingService.popularCropPresets.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final preset = CropSellingService.popularCropPresets[index];
              final isSelected = _selectedUrl == preset.imageUrl;

              return GestureDetector(
                onTap: () => _selectUrl(preset.imageUrl),
                child: Container(
                  width: 72,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isSelected
                          ? (isDark
                              ? AppTheme.emeraldAccent
                              : AppTheme.primaryGreen)
                          : Colors.transparent,
                      width: 2.2,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: CachedNetworkImage(
                            imageUrl: preset.imageUrl,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned.fill(
                          child: Container(
                            color: Colors.black.withValues(
                                alpha: isSelected ? 0.2 : 0.45),
                          ),
                        ),
                        Positioned(
                          bottom: 4,
                          left: 4,
                          right: 4,
                          child: Text(
                            preset.cropName.split(' ').first,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),

        if (_showCustomInput) ...[
          const SizedBox(height: 12),
          TextFormField(
            controller: _customUrlController,
            decoration: InputDecoration(
              labelText: 'Direct Image Link (https://...)',
              hintText: 'Paste web image URL',
              prefixIcon: const Icon(Icons.link_rounded),
              suffixIcon: IconButton(
                icon: const Icon(Icons.check_circle_rounded,
                    color: AppTheme.emeraldAccent),
                onPressed: () {
                  if (_customUrlController.text.trim().isNotEmpty) {
                    _selectUrl(_customUrlController.text.trim());
                  }
                },
              ),
            ),
            onFieldSubmitted: (val) {
              if (val.trim().isNotEmpty) {
                _selectUrl(val.trim());
              }
            },
          ),
        ],
      ],
    );
  }
}
