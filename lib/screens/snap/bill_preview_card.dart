import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/extensions.dart';
import '../../models/bill_item.dart';
import '../../providers/split_provider.dart';

class BillPreviewCard extends StatelessWidget {
  final List<BillItem> items;
  final List<TaxLine> taxLines;
  final double subtotal;
  final double gstPercent;
  final double serviceChargePercent;
  final double vatPercent;
  final double total;
  final String restaurantName;
  final void Function(String itemId) onRemove;
  final VoidCallback onSplitTap;
  final VoidCallback onUploadMore;
  final void Function(double newTotal)? onTotalEdit;

  const BillPreviewCard({
    super.key,
    required this.items,
    this.taxLines = const [],
    required this.subtotal,
    required this.gstPercent,
    required this.serviceChargePercent,
    this.vatPercent = 0,
    required this.total,
    required this.restaurantName,
    required this.onRemove,
    required this.onSplitTap,
    required this.onUploadMore,
    this.onTotalEdit,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        restaurantName,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const Divider(height: 20),
                      _row(context, 'Subtotal', subtotal.toRupees()),
                      if (taxLines.isNotEmpty)
                        ...taxLines.map(
                          (t) => _row(
                            context,
                            '${t.name} (${t.percent.toStringAsFixed(1)}%)',
                            t.amount.toRupees(),
                          ),
                        )
                      else ...[
                        if (gstPercent > 0)
                          _row(
                            context,
                            'GST (${gstPercent.toStringAsFixed(0)}%)',
                            (subtotal * gstPercent / 100).toRupees(),
                          ),
                        if (serviceChargePercent > 0)
                          _row(
                            context,
                            'Service (${serviceChargePercent.toStringAsFixed(0)}%)',
                            (subtotal * serviceChargePercent / 100).toRupees(),
                          ),
                        if (vatPercent > 0)
                          _row(
                            context,
                            'VAT (${vatPercent.toStringAsFixed(0)}%)',
                            (items
                                        .where((i) => i.isAlcohol)
                                        .fold(0.0, (sum, i) => sum + i.total) *
                                    vatPercent /
                                    100)
                                .toRupees(),
                          ),
                      ],
                      const Divider(height: 16),
                      _TotalRow(total: total, onEdit: onTotalEdit),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${items.length} items — swipe left to remove',
                style: Theme.of(
                  context,
                ).textTheme.labelMedium?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
              ...items.asMap().entries.map(
                (e) => _itemTile(e.key, e.value, context, cs),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: FilledButton.icon(
            onPressed: onSplitTap,
            icon: const Icon(Icons.people),
            label: const Text('Split this'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: OutlinedButton.icon(
            onPressed: onUploadMore,
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: const Text('Upload more bills'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
            ),
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
        Text(value),
      ],
    ),
  );

  Widget _itemTile(
    int index,
    BillItem item,
    BuildContext context,
    ColorScheme cs,
  ) {
    return Dismissible(
      key: Key(item.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: cs.error,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(Icons.delete, color: cs.onError),
      ),
      onDismissed: (_) => onRemove(item.id),
      child: Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: cs.primaryContainer,
            child: Text(
              '${item.quantity}',
              style: TextStyle(
                color: cs.onPrimaryContainer,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          title: Text(item.name),
          subtitle: item.assignedTo.isNotEmpty
              ? Text(
                  item.assignedTo.join(', '),
                  style: TextStyle(color: cs.primary, fontSize: 12),
                )
              : null,
          trailing: Text(
            item.total.toRupees(),
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  final double total;
  final void Function(double newTotal)? onEdit;

  const _TotalRow({required this.total, this.onEdit});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final canEdit = onEdit != null;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'Total',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        GestureDetector(
          onTap: canEdit ? () => _showEditDialog(context) : null,
          child: Row(
            children: [
              Text(
                total.toRupees(),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: cs.primary,
                ),
              ),
              if (canEdit) ...[
                const SizedBox(width: 4),
                Icon(Icons.edit, size: 16, color: cs.primary),
              ],
            ],
          ),
        ),
      ],
    );
  }

  void _showEditDialog(BuildContext context) {
    final controller = TextEditingController(text: total.toStringAsFixed(2));
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Total'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
          ],
          decoration: const InputDecoration(
            labelText: 'Total amount (₹)',
            prefixText: '₹ ',
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final newTotal = double.tryParse(controller.text);
              if (newTotal != null && newTotal > 0) {
                onEdit?.call(newTotal);
                Navigator.pop(context);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
