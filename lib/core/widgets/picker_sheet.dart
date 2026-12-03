import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Mobile-native single-choice picker: a modal bottom sheet with a drag
/// handle, safe-area padding and 48dp+ rows. Returns the chosen value.
Future<T?> showPickerSheet<T>(
  BuildContext context, {
  required String title,
  required List<(T value, String label)> options,
  T? selected,
}) {
  HapticFeedback.lightImpact();
  return showModalBottomSheet<T>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                for (final (value, label) in options)
                  ListTile(
                    minTileHeight: 52,
                    title: Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: value == selected
                        ? const Icon(Icons.check_rounded)
                        : null,
                    selected: value == selected,
                    onTap: () => Navigator.of(context).pop(value),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// A read-only form field that opens [showPickerSheet] when tapped.
class PickerField<T> extends StatelessWidget {
  const PickerField({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
    this.errorText,
  });

  final String label;
  final List<(T value, String label)> options;
  final T? value;
  final ValueChanged<T>? onChanged;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final current = options.where((o) => o.$1 == value).firstOrNull?.$2;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onChanged == null
          ? null
          : () async {
              final picked = await showPickerSheet<T>(
                context,
                title: label,
                options: options,
                selected: value,
              );
              if (picked != null) onChanged!(picked);
            },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          errorText: errorText,
          suffixIcon: const Icon(Icons.expand_more_rounded),
        ),
        child: Text(
          current ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
