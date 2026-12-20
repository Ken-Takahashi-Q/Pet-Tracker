import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/ambient_background.dart';
import '../../core/widgets/glass_surface.dart';
import '../../data/local/database_providers.dart';
import '../../data/local/tables.dart';
import '../../domain/activity_subcategory.dart';

class SubcategoryManagementScreen extends ConsumerStatefulWidget {
  const SubcategoryManagementScreen({super.key});

  @override
  ConsumerState<SubcategoryManagementScreen> createState() =>
      _SubcategoryManagementScreenState();
}

class _SubcategoryManagementScreenState
    extends ConsumerState<SubcategoryManagementScreen> {
  EventType _selectedType = EventType.vaccine;

  Future<void> _editSubcategory(
    String householdId, {
    ActivitySubcategory? existing,
  }) async {
    final s = ref.read(stringsProvider);
    final enController = TextEditingController(text: existing?.nameEn ?? '');
    final thController = TextEditingController(text: existing?.nameTh ?? '');
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          existing == null
              ? (s.isThai ? 'เพิ่มหมวดย่อย' : 'Add subcategory')
              : (s.isThai ? 'แก้ไขหมวดย่อย' : 'Edit subcategory'),
        ),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: enController,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'English name'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? (s.isThai
                          ? 'กรุณากรอกชื่อภาษาอังกฤษ'
                          : 'Enter an English name')
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: thController,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: s.isThai ? 'ชื่อภาษาไทย' : 'Thai name',
                  helperText: s.isThai
                      ? 'ไม่กรอกได้ ระบบจะใช้ชื่อภาษาอังกฤษแทน'
                      : 'Optional. English name is used as a fallback.',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(dialogContext).pop(true);
              }
            },
            child: Text(s.save),
          ),
        ],
      ),
    );
    if (saved == true && mounted) {
      try {
        final db = ref.read(appDatabaseProvider);
        if (existing == null) {
          await db.addActivitySubcategory(
            householdId: householdId,
            eventType: _selectedType,
            nameEn: enController.text,
            nameTh: thController.text,
          );
        } else {
          await db.renameActivitySubcategory(
            id: existing.id,
            nameEn: enController.text,
            nameTh: thController.text,
          );
        }
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                error is StateError
                    ? (s.isThai
                          ? 'มีหมวดย่อยชื่อนี้อยู่แล้ว'
                          : 'A subcategory with this name already exists.')
                    : (s.isThai
                          ? 'บันทึกไม่สำเร็จ กรุณาลองอีกครั้ง'
                          : 'Could not save the subcategory. Try again.'),
              ),
            ),
          );
        }
      }
    }
    enController.dispose();
    thController.dispose();
  }

  Future<void> _deleteSubcategory(ActivitySubcategory item) async {
    final s = ref.read(stringsProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(s.isThai ? 'ลบหมวดย่อยนี้?' : 'Delete this subcategory?'),
        content: Text(
          s.isThai
              ? 'รายการเก่าจะยังคงเก็บ ID เดิมไว้ แต่จะไม่สามารถเลือกหมวดนี้กับรายการใหม่ได้'
              : 'Existing records keep their ID. This subcategory will no longer be available for new records.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(s.delete),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await ref
          .read(appDatabaseProvider)
          .softDeleteActivitySubcategory(item.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final subtext = theme.colorScheme.onSurfaceVariant;
    final householdAsync = ref.watch(localHouseholdIdProvider);

    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          child: householdAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(
              child: Text(
                s.isThai ? 'โหลดข้อมูลไม่สำเร็จ' : 'Could not load household.',
              ),
            ),
            data: (householdId) {
              final itemsAsync = ref.watch(
                activitySubcategoriesStreamProvider(_selectedType),
              );
              final items =
                  itemsAsync.valueOrNull ?? const <ActivitySubcategory>[];
              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => context.pop(),
                        icon: Icon(Icons.chevron_left, color: onSurface),
                      ),
                      Expanded(
                        child: Text(
                          s.isThai ? 'จัดการหมวดย่อย' : 'Manage subcategories',
                          textAlign: TextAlign.center,
                          style: AppTheme.headingStyle(
                            fontSize: 21,
                            color: onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                  const SizedBox(height: 14),
                  GlassSurface(
                    borderRadius: 22,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.isThai ? 'ประเภทกิจกรรม' : 'Activity type',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: subtext,
                          ),
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<EventType>(
                          initialValue: _selectedType,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                          items: [
                            for (final type in EventType.values)
                              DropdownMenuItem(
                                value: type,
                                child: Text(s.eventTypeLabel(type)),
                              ),
                          ],
                          onChanged: (type) {
                            if (type != null) {
                              setState(() => _selectedType = type);
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => _editSubcategory(householdId),
                            icon: const Icon(Icons.add_rounded),
                            label: Text(
                              s.isThai ? 'เพิ่มหมวดย่อย' : 'Add subcategory',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (itemsAsync.isLoading && !itemsAsync.hasValue)
                    const Center(child: CircularProgressIndicator())
                  else if (items.isEmpty)
                    GlassSurface(
                      borderRadius: 20,
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        s.isThai
                            ? 'ยังไม่มีหมวดย่อยที่กำหนดเองสำหรับประเภทนี้'
                            : 'No custom subcategories for this activity type yet.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: subtext,
                        ),
                      ),
                    )
                  else
                    GlassSurface(
                      borderRadius: 22,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        children: [
                          for (var i = 0; i < items.length; i++) ...[
                            ListTile(
                              title: Text(
                                items[i].displayName(isThai: s.isThai),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: onSurface,
                                ),
                              ),
                              subtitle: Text(
                                s.isThai ? items[i].nameEn : items[i].nameTh,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: subtext,
                                ),
                              ),
                              trailing: Wrap(
                                spacing: 0,
                                children: [
                                  IconButton(
                                    tooltip: s.edit,
                                    onPressed: () => _editSubcategory(
                                      householdId,
                                      existing: items[i],
                                    ),
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 19,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: s.delete,
                                    onPressed: () =>
                                        _deleteSubcategory(items[i]),
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 19,
                                      color: theme.colorScheme.error,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (i != items.length - 1)
                              Divider(
                                height: 1,
                                indent: 16,
                                endIndent: 16,
                                color: onSurface.withValues(alpha: 0.08),
                              ),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    s.isThai
                        ? 'การเปลี่ยนชื่อจะไม่เปลี่ยน ID ของหมวด และการลบจะเก็บประวัติเดิมไว้'
                        : 'Renaming never changes a subcategory ID. Deleting hides it from new entries while preserving history.',
                    style: theme.textTheme.bodySmall?.copyWith(color: subtext),
                    textAlign: TextAlign.center,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
