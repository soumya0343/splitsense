// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:splitsense/models/bill_item.dart';
import 'package:splitsense/models/split_entry.dart';
import 'package:splitsense/services/claude_service.dart';

// Since _computeSplits is package-private we expose a thin wrapper in the
// main library for testing. See claude_service.dart `computeSplitsForTest`.
void main() {
  // We test the ClaudeService.computeSplitsForTest method.
  final svc = ClaudeService();
  const eps = 0.005; // tolerance for floating point

  BillItem item(String name, double total, {bool alcohol = false, List<String>? assigned}) =>
      BillItem(
        id: name,
        name: name,
        quantity: 1,
        unitPrice: total,
        total: total,
        isAlcohol: alcohol,
        assignedTo: assigned ?? [],
      );

  group('_computeSplits — equal split', () {
    test('4 people equal split with 5% GST + 10% SC', () {
      final items = [
        item('Butter Chicken', 400, assigned: ['A', 'B', 'C', 'D']),
        item('Naan', 100, assigned: ['A', 'B', 'C', 'D']),
      ];
      // subtotal = 500, gst=5%, sc=10% → total = 500*1.15 = 575
      final splits = svc.computeSplitsForTest(
        items: items,
        members: ['A', 'B', 'C', 'D'],
        subtotal: 500,
        gstPercent: 5,
        serviceChargePercent: 10,
        vatPercent: 0,
        billTotal: 575,
      );
      expect(splits.length, 4);
      final total = splits.fold(0.0, (s, e) => s + e.amount);
      expect((total - 575).abs(), lessThan(eps), reason: 'sum must equal bill total');
      for (final s in splits) {
        expect((s.amount - 143.75).abs(), lessThan(eps),
            reason: '${s.personName} should pay 143.75');
      }
    });

    test('Rounding correction: sum always equals billTotal exactly', () {
      // 3 people, bill = 100 (non-divisible)
      final items = [item('Food', 100, assigned: ['A', 'B', 'C'])];
      final splits = svc.computeSplitsForTest(
        items: items,
        members: ['A', 'B', 'C'],
        subtotal: 100,
        gstPercent: 0,
        serviceChargePercent: 0,
        vatPercent: 0,
        billTotal: 100,
      );
      final sum = splits.fold(0.0, (s, e) => s + e.amount);
      expect((sum - 100).abs(), lessThan(eps));
    });

    test('Unassigned items are split among all members', () {
      final items = [item('Mystery dish', 120)]; // no assigned_to
      final splits = svc.computeSplitsForTest(
        items: items,
        members: ['A', 'B'],
        subtotal: 120,
        gstPercent: 0,
        serviceChargePercent: 0,
        vatPercent: 0,
        billTotal: 120,
      );
      expect(splits.length, 2);
      final sum = splits.fold(0.0, (s, e) => s + e.amount);
      expect((sum - 120).abs(), lessThan(eps));
    });
  });

  group('_computeSplits — alcohol + VAT', () {
    test('VAT applies only to alcohol orderer', () {
      // A orders food 200, B orders beer 100 (alcohol)
      // gst 5%, sc 0%, vat 20% (on alcohol only)
      // A subtotal: 200, A total: 200*1.05 = 210
      // B subtotal: 100, B total: 100*(1.05+0.20) = 125
      // bill total: 335
      final items = [
        item('Pasta', 200, assigned: ['A']),
        item('Beer', 100, alcohol: true, assigned: ['B']),
      ];
      final splits = svc.computeSplitsForTest(
        items: items,
        members: ['A', 'B'],
        subtotal: 300,
        gstPercent: 5,
        serviceChargePercent: 0,
        vatPercent: 20,
        billTotal: 335,
      );
      final aShare = splits.firstWhere((s) => s.personName == 'A').amount;
      final bShare = splits.firstWhere((s) => s.personName == 'B').amount;
      expect((aShare - 210).abs(), lessThan(eps));
      expect((bShare - 125).abs(), lessThan(eps));
      expect((aShare + bShare - 335).abs(), lessThan(eps));
    });
  });

  group('_computeSplits — itemised split', () {
    test('Each person pays only for their items', () {
      final items = [
        item('Pizza', 300, assigned: ['Rahul']),
        item('Pasta', 200, assigned: ['Priya']),
        item('Coke', 100, assigned: ['Rahul', 'Priya']),
      ];
      // subtotal=600, no tax, billTotal=600
      // Rahul: 300 + 50 = 350, Priya: 200 + 50 = 250
      final splits = svc.computeSplitsForTest(
        items: items,
        members: ['Rahul', 'Priya'],
        subtotal: 600,
        gstPercent: 0,
        serviceChargePercent: 0,
        vatPercent: 0,
        billTotal: 600,
      );
      final rahul = splits.firstWhere((s) => s.personName == 'Rahul').amount;
      final priya = splits.firstWhere((s) => s.personName == 'Priya').amount;
      expect((rahul - 350).abs(), lessThan(eps));
      expect((priya - 250).abs(), lessThan(eps));
      expect((rahul + priya - 600).abs(), lessThan(eps));
    });
  });
}
