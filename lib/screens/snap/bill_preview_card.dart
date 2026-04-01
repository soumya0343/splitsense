import 'package:flutter/material.dart';
import '../../core/extensions.dart';
import '../../models/bill_item.dart';

class BillPreviewCard extends StatelessWidget {
  final List<BillItem> items;
  final double subtotal;
  final double gstPercent;
  final double serviceChargePercent;
  final double total;
  final String restaurantName;
  final void Function(String itemId) onRemove;
  final VoidCallback onSplitTap;

  const BillPreviewCard({
    super.key,
    required this.items,
    required this.subtotal,
    required this.gstPercent,
    required this.serviceChargePercent,
    required this.total,
    required this.restaurantName,
    required this.onRemove,
    required this.onSplitTap,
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
                      Text(restaurantName,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold)),
                      const Divider(height: 20),
                      _row(context, 'Subtotal', subtotal.toRupees()),
                      if (gstPercent > 0)
                        _row(context, 'GST (${gstPercent.toStringAsFixed(0)}%)',
                            (subtotal * gstPercent / 100).toRupees()),
                      if (serviceChargePercent > 0)
                        _row(
                            context,
                            'Service (${serviceChargePercent.toStringAsFixed(0)}%)',
                            (subtotal * serviceChargePercent / 100).toRupees()),
                      const Divider(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Total',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold)),
                          Text(total.toRupees(),
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: cs.primary)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text('${items.length} items — swipe left to remove',
                  style: Theme.of(context)
                      .textTheme
                      .labelMedium
                      ?.copyWith(color: cs.onSurfaceVariant)),
              const SizedBox(height: 8),
              ...items.asMap().entries.map((e) => _itemTile(e.key, e.value, context, cs)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: FilledButton.icon(
            onPressed: onSplitTap,
            icon: const Icon(Icons.people),
            label: const Text('Split this'),
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52)),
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

  Widget _itemTile(int index, BillItem item, BuildContext context, ColorScheme cs) {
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
            child: Text('${item.quantity}',
                style: TextStyle(
                    color: cs.onPrimaryContainer,
                    fontWeight: FontWeight.bold)),
          ),
          title: Text(item.name),
          subtitle: item.assignedTo.isNotEmpty
              ? Text(item.assignedTo.join(', '),
                  style: TextStyle(color: cs.primary, fontSize: 12))
              : null,
          trailing: Text(item.total.toRupees(),
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }
}
