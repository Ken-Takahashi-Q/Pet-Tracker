import 'package:material_ui/material_ui.dart';

import '../../domain/breeds.dart';
import '../theme/app_theme.dart';
import 'glass_surface.dart';

/// Type-to-find breed selector backed by species-specific presets,
/// while still allowing free-text custom breeds.
class BreedPickerField extends StatefulWidget {
  const BreedPickerField({
    super.key,
    required this.controller,
    required this.species,
    this.isThai = false,
    this.onChanged,
  });

  final TextEditingController controller;
  final String species;
  final bool isThai;
  final VoidCallback? onChanged;

  @override
  State<BreedPickerField> createState() => _BreedPickerFieldState();
}

class _BreedPickerFieldState extends State<BreedPickerField> {
  final FocusNode _focusNode = FocusNode();
  final TextEditingController _displayController = TextEditingController();
  bool _isOpen = false;
  bool _allowKeyboard = false;
  bool _syncing = false;

  String get _clearTooltip => widget.isThai ? 'ล้างสายพันธุ์' : 'Clear breed';

  String get _searchTooltip =>
      widget.isThai ? 'ค้นหาหรือพิมพ์สายพันธุ์' : 'Search / type breed';

  String get _showTooltip => widget.isThai ? 'แสดงสายพันธุ์' : 'Show breeds';

  String get _hideTooltip => widget.isThai ? 'ซ่อนสายพันธุ์' : 'Hide breeds';

  String get _emptyMessage =>
      widget.isThai ? 'พิมพ์ชื่อสายพันธุ์เอง' : 'Enter a custom breed.';

  @override
  void initState() {
    super.initState();
    _syncDisplayFromModel();
    _focusNode.addListener(_handleFocusChange);
    widget.controller.addListener(_handleControllerChange);
  }

  @override
  void didUpdateWidget(covariant BreedPickerField oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChange);
      widget.controller.addListener(_handleControllerChange);
      _syncDisplayFromModel();
    } else if (oldWidget.isThai != widget.isThai && !_allowKeyboard) {
      _syncDisplayFromModel();
    }

    if (oldWidget.species != widget.species &&
        breedsForSpecies(widget.species).isEmpty) {
      _isOpen = false;
      _allowKeyboard = false;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    widget.controller.removeListener(_handleControllerChange);
    _focusNode.dispose();
    _displayController.dispose();
    super.dispose();
  }

  void _syncDisplayFromModel() {
    final canonical = widget.controller.text.trim();
    final displayText = canonical.isEmpty
        ? ''
        : breedDisplayName(canonical, isThai: widget.isThai);
    if (_displayController.text != displayText) {
      _syncing = true;
      _displayController.value = TextEditingValue(
        text: displayText,
        selection: TextSelection.collapsed(offset: displayText.length),
      );
      _syncing = false;
    }
  }

  void _handleFocusChange() {
    if (!mounted) return;

    if (_focusNode.hasFocus) {
      if (_allowKeyboard && breedsForSpecies(widget.species).isNotEmpty) {
        setState(() => _isOpen = true);
      }
    } else if (_allowKeyboard) {
      setState(() {
        _allowKeyboard = false;
        _isOpen = false;
      });
      _syncDisplayFromModel();
    }
  }

  void _handleControllerChange() {
    if (_syncing) return;
    if (!_allowKeyboard) {
      _syncDisplayFromModel();
    }
    if (mounted) setState(() {});
  }

  void _selectBreed(String breed) {
    // Keep the original English value in widget.controller for DB consistency,
    // while showing the translated name in _displayController.
    _syncing = true;
    widget.controller.value = TextEditingValue(
      text: breed,
      selection: TextSelection.collapsed(offset: breed.length),
    );
    final displayText = breedDisplayName(breed, isThai: widget.isThai);
    _displayController.value = TextEditingValue(
      text: displayText,
      selection: TextSelection.collapsed(offset: displayText.length),
    );
    _syncing = false;

    _focusNode.unfocus();
    setState(() {
      _allowKeyboard = false;
      _isOpen = false;
    });
    widget.onChanged?.call();
  }

  void _toggleDropdown() {
    if (breedsForSpecies(widget.species).isEmpty) return;

    if (_isOpen) {
      _focusNode.unfocus();
      setState(() {
        _allowKeyboard = false;
        _isOpen = false;
      });
    } else {
      _focusNode.unfocus();
      setState(() {
        _allowKeyboard = false;
        _isOpen = true;
      });
    }
  }

  void _enableSearch() {
    setState(() {
      _allowKeyboard = true;
      if (breedsForSpecies(widget.species).isNotEmpty) {
        _isOpen = true;
      }
    });
    _focusNode.requestFocus();
  }

  List<String> _getFilteredBreeds() {
    final sorted = sortedBreedsForSpecies(
      widget.species,
      isThai: widget.isThai,
    );
    final query = _allowKeyboard ? _displayController.text.trim() : '';
    if (query.isEmpty) return sorted;

    return filterBreeds(widget.species, query, isThai: widget.isThai);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;

    final allBreeds = sortedBreedsForSpecies(
      widget.species,
      isThai: widget.isThai,
    );
    final filtered = _getFilteredBreeds();

    final showDropdown = _isOpen && allBreeds.isNotEmpty;
    final hasPresets = allBreeds.isNotEmpty;
    final isReadOnly = hasPresets && !_allowKeyboard;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassSurface(
          borderRadius: 16,
          padding: const EdgeInsets.only(left: 16, right: 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _displayController,
                  focusNode: _focusNode,
                  readOnly: isReadOnly,
                  showCursor: !isReadOnly,
                  textCapitalization: TextCapitalization.words,
                  onTap: () {
                    if (isReadOnly) {
                      _toggleDropdown();
                    } else if (hasPresets && !_isOpen) {
                      setState(() => _isOpen = true);
                    }
                  },
                  onChanged: (value) {
                    if (!_syncing) {
                      _syncing = true;
                      widget.controller.value = TextEditingValue(
                        text: value,
                        selection: TextSelection.collapsed(
                          offset: value.length,
                        ),
                      );
                      _syncing = false;
                    }
                    setState(() {
                      if (hasPresets && !_isOpen) {
                        _isOpen = true;
                      }
                    });
                    widget.onChanged?.call();
                  },
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: const InputDecoration(border: InputBorder.none),
                ),
              ),
              if (hasPresets && !_allowKeyboard)
                IconButton(
                  tooltip: _searchTooltip,
                  onPressed: _enableSearch,
                  icon: Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: subtextColor,
                  ),
                ),
              if (widget.controller.text.isNotEmpty ||
                  _displayController.text.isNotEmpty)
                IconButton(
                  tooltip: _clearTooltip,
                  onPressed: () {
                    _syncing = true;
                    widget.controller.clear();
                    _displayController.clear();
                    _syncing = false;
                    setState(() {});
                    widget.onChanged?.call();
                  },
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: subtextColor,
                  ),
                ),
              if (hasPresets)
                IconButton(
                  tooltip: showDropdown ? _hideTooltip : _showTooltip,
                  onPressed: _toggleDropdown,
                  icon: Icon(
                    showDropdown
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: subtextColor,
                  ),
                ),
            ],
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: showDropdown
              ? Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: GlassSurface(
                    borderRadius: 16,
                    fillAlpha: 0.78,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 200),
                      child: filtered.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                _emptyMessage,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: subtextColor,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) => Divider(
                                height: 1,
                                indent: 14,
                                endIndent: 14,
                                color: onSurface.withValues(alpha: 0.08),
                              ),
                              itemBuilder: (context, index) {
                                final breed = filtered[index];

                                final displayName = breedDisplayName(
                                  breed,
                                  isThai: widget.isThai,
                                );

                                final isSelected =
                                    widget.controller.text
                                        .trim()
                                        .toLowerCase() ==
                                    breed.toLowerCase();

                                return InkWell(
                                  onTap: () => _selectBreed(breed),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 11,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            displayName,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  fontWeight: isSelected
                                                      ? FontWeight.w800
                                                      : FontWeight.w600,
                                                  color: onSurface,
                                                ),
                                          ),
                                        ),
                                        if (isSelected)
                                          const Icon(
                                            Icons.check_rounded,
                                            size: 18,
                                            color: AppColors.secondary,
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}
