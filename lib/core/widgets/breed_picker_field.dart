import 'package:material_ui/material_ui.dart';

import '../../domain/breeds.dart';
import '../theme/app_theme.dart';
import 'glass_surface.dart';

/// Type-to-find breed selector backed by species-specific presets, while still
/// allowing free-text custom breeds.
class BreedPickerField extends StatefulWidget {
  const BreedPickerField({
    super.key,
    required this.controller,
    required this.species,
    required this.hintText,
    this.onChanged,
  });

  final TextEditingController controller;
  final String species;
  final String hintText;
  final VoidCallback? onChanged;

  @override
  State<BreedPickerField> createState() => _BreedPickerFieldState();
}

class _BreedPickerFieldState extends State<BreedPickerField> {
  final FocusNode _focusNode = FocusNode();
  bool _isOpen = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
    widget.controller.addListener(_handleControllerChange);
  }

  @override
  void didUpdateWidget(covariant BreedPickerField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChange);
      widget.controller.addListener(_handleControllerChange);
    }
    if (oldWidget.species != widget.species &&
        breedsForSpecies(widget.species).isEmpty) {
      _isOpen = false;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    widget.controller.removeListener(_handleControllerChange);
    _focusNode.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (!mounted) return;
    if (_focusNode.hasFocus) {
      if (breedsForSpecies(widget.species).isNotEmpty) {
        setState(() => _isOpen = true);
      }
    } else {
      setState(() => _isOpen = false);
    }
  }

  void _handleControllerChange() {
    if (mounted) setState(() {});
  }

  void _selectBreed(String breed) {
    widget.controller.value = TextEditingValue(
      text: breed,
      selection: TextSelection.collapsed(offset: breed.length),
    );
    _focusNode.unfocus();
    setState(() => _isOpen = false);
    widget.onChanged?.call();
  }

  void _toggleDropdown() {
    if (breedsForSpecies(widget.species).isEmpty) return;
    if (_isOpen) {
      _focusNode.unfocus();
      setState(() => _isOpen = false);
    } else {
      _focusNode.requestFocus();
      setState(() => _isOpen = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final allBreeds = breedsForSpecies(widget.species);
    final filtered = filterBreeds(widget.species, widget.controller.text);
    final showDropdown = _isOpen && allBreeds.isNotEmpty && filtered.isNotEmpty;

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
                  controller: widget.controller,
                  focusNode: _focusNode,
                  textCapitalization: TextCapitalization.words,
                  onTap: () {
                    if (allBreeds.isNotEmpty && !_isOpen) {
                      setState(() => _isOpen = true);
                    }
                  },
                  onChanged: (_) {
                    if (allBreeds.isNotEmpty && !_isOpen) {
                      setState(() => _isOpen = true);
                    }
                    widget.onChanged?.call();
                  },
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: widget.hintText,
                  ),
                ),
              ),
              if (widget.controller.text.isNotEmpty)
                IconButton(
                  tooltip: 'Clear breed',
                  onPressed: () {
                    widget.controller.clear();
                    if (allBreeds.isNotEmpty) {
                      _focusNode.requestFocus();
                      setState(() => _isOpen = true);
                    }
                    widget.onChanged?.call();
                  },
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: subtextColor,
                  ),
                ),
              if (allBreeds.isNotEmpty)
                IconButton(
                  tooltip: showDropdown ? 'Hide breeds' : 'Show breeds',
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
                      child: ListView.separated(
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
                          final isSelected =
                              widget.controller.text.trim().toLowerCase() ==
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
                                      breed,
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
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
