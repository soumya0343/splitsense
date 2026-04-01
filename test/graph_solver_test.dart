import 'package:flutter_test/flutter_test.dart';
import 'package:splitsense/services/graph_solver.dart';

void main() {
  final solver = GraphSolver();
  const vpas = <String, String>{};

  group('GraphSolver', () {
    test('2 people — simple debt', () {
      final balances = {'Alice': 100.0, 'Bob': -100.0};
      final txns = solver.solve(balances, vpas);
      expect(txns.length, 1);
      expect(txns.first.from, 'Bob');
      expect(txns.first.to, 'Alice');
      expect(txns.first.amount, 100.0);
    });

    test('3 people — one creditor two debtors', () {
      final balances = {'Alice': 200.0, 'Bob': -120.0, 'Carol': -80.0};
      final txns = solver.solve(balances, vpas);
      expect(txns.length, 2);
      final total = txns.fold(0.0, (s, t) => s + t.amount);
      expect(total.toStringAsFixed(2), '200.00');
    });

    test('already balanced — no transactions', () {
      final balances = {'Alice': 0.0, 'Bob': 0.0};
      final txns = solver.solve(balances, vpas);
      expect(txns.isEmpty, true);
    });

    test('single payer — 4 people', () {
      // Alice paid for everyone, each owes 250
      final balances = GraphSolver.computeBalances(
        paid: {'Alice': 1000.0, 'Bob': 0.0, 'Carol': 0.0, 'Dev': 0.0},
        owes: {'Alice': 250.0, 'Bob': 250.0, 'Carol': 250.0, 'Dev': 250.0},
      );
      final txns = solver.solve(balances, vpas);
      expect(txns.length, 3);
      for (final t in txns) {
        expect(t.to, 'Alice');
        expect(t.amount, 250.0);
      }
    });

    test('5 people — result has ≤ N-1 transactions', () {
      final balances = {
        'Rahul': 400.0,
        'Dev': -236.0,
        'Ankit': -194.0,
        'Meera': -312.0,
        'Priya': 312.0,
        'Sakshi': -430.0,
        'Kiran': 460.0,
      };
      final txns = solver.solve(balances, vpas);
      expect(txns.length, lessThanOrEqualTo(balances.length - 1));
      // Each person's net cash flow from transactions should equal their balance.
      // Creditors receive money (+), debtors pay out (-).
      final netByPerson = <String, double>{};
      for (final t in txns) {
        netByPerson[t.from] = (netByPerson[t.from] ?? 0) - t.amount;
        netByPerson[t.to] = (netByPerson[t.to] ?? 0) + t.amount;
      }
      for (final entry in balances.entries) {
        final diff = (netByPerson[entry.key] ?? 0.0) - entry.value;
        expect(diff.abs(), lessThan(0.02),
            reason: '${entry.key} not fully settled');
      }
    });

    test('10 people — result has ≤ N-1 transactions', () {
      final balances = {
        'A': 500.0,
        'B': -100.0,
        'C': -200.0,
        'D': 300.0,
        'E': -150.0,
        'F': -350.0,
        'G': 200.0,
        'H': -100.0,
        'I': 50.0,
        'J': -150.0,
      };
      final txns = solver.solve(balances, vpas);
      expect(txns.length, lessThanOrEqualTo(balances.length - 1));
    });

    test('person owes themselves — skipped', () {
      // Edge case: after rounding, from == to should not appear
      final balances = {'Alice': 0.005, 'Bob': -0.005};
      final txns = solver.solve(balances, vpas);
      // Amounts below 0.01 threshold should produce no transactions
      expect(txns.isEmpty, true);
    });

    test('computeBalances helper', () {
      final b = GraphSolver.computeBalances(
        paid: {'Alice': 300.0, 'Bob': 0.0, 'Carol': 0.0},
        owes: {'Alice': 100.0, 'Bob': 100.0, 'Carol': 100.0},
      );
      expect(b['Alice'], 200.0);
      expect(b['Bob'], -100.0);
      expect(b['Carol'], -100.0);
    });
  });
}
