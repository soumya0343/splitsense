import '../models/transaction.dart';

/// Greedy min-cash-flow algorithm.
/// Given a map of person → net balance (positive = owed money, negative = owes money),
/// returns the minimum set of transactions to settle all debts.
/// Result always has ≤ N-1 transactions for N people.
class GraphSolver {
  List<Transaction> solve(Map<String, double> rawBalances, Map<String, String> vpas) {
    // Round all balances to 2 decimal places to avoid floating-point drift
    final balances = rawBalances.map(
      (name, amount) => MapEntry(name, double.parse(amount.toStringAsFixed(2))),
    );

    final creditors = <MapEntry<String, double>>[];
    final debtors = <MapEntry<String, double>>[];

    for (final entry in balances.entries) {
      if (entry.value > 0.01) {
        creditors.add(entry);
      } else if (entry.value < -0.01) {
        debtors.add(entry);
      }
    }

    // Sort by absolute amount descending for greedy matching
    creditors.sort((a, b) => b.value.compareTo(a.value));
    debtors.sort((a, b) => a.value.compareTo(b.value)); // most negative first

    final creditMap = {for (var e in creditors) e.key: e.value};
    final debtMap = {for (var e in debtors) e.key: e.value};

    final transactions = <Transaction>[];
    int idxC = 0;
    int idxD = 0;
    final creditorKeys = creditMap.keys.toList();
    final debtorKeys = debtMap.keys.toList();

    while (idxC < creditorKeys.length && idxD < debtorKeys.length) {
      final creditor = creditorKeys[idxC];
      final debtor = debtorKeys[idxD];

      final creditAmt = creditMap[creditor]!;
      final debtAmt = debtMap[debtor]!.abs();

      final payment = creditAmt < debtAmt ? creditAmt : debtAmt;
      final roundedPayment = double.parse(payment.toStringAsFixed(2));

      if (roundedPayment > 0.01 && debtor != creditor) {
        transactions.add(Transaction(
          id: 't${transactions.length + 1}',
          from: debtor,
          to: creditor,
          amount: roundedPayment,
          toVpa: vpas[creditor] ?? '${creditor.toLowerCase()}@paytm',
        ));
      }

      creditMap[creditor] = double.parse((creditAmt - payment).toStringAsFixed(2));
      debtMap[debtor] = double.parse((debtMap[debtor]! + payment).toStringAsFixed(2));

      if (creditMap[creditor]! < 0.01) idxC++;
      if (debtMap[debtor]!.abs() < 0.01) idxD++;
    }

    return transactions;
  }

  /// Compute net balances from a list of who-paid-what.
  /// [paid] maps person → amount they paid out of pocket.
  /// [owes] maps person → amount they owe (their share of total).
  static Map<String, double> computeBalances({
    required Map<String, double> paid,
    required Map<String, double> owes,
  }) {
    final allPeople = {...paid.keys, ...owes.keys};
    return {
      for (final p in allPeople)
        p: double.parse(((paid[p] ?? 0.0) - (owes[p] ?? 0.0)).toStringAsFixed(2)),
    };
  }
}
