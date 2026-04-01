import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/group.dart';
import '../models/transaction.dart';
import '../models/trust_score.dart';

class StorageService {
  static const _keyGroup = 'active_group';
  static const _keyTransactions = 'transactions';
  static const _keyTrustScores = 'trust_scores';

  // ---------------------------------------------------------------------------
  // Group / Chat
  // ---------------------------------------------------------------------------

  Future<void> saveGroup(Group group) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyGroup, jsonEncode(group.toJson()));
  }

  Future<Group?> loadGroup() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyGroup);
    if (raw == null) return null;
    try {
      return Group.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> clearGroup() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyGroup);
  }

  // ---------------------------------------------------------------------------
  // Transactions
  // ---------------------------------------------------------------------------

  Future<void> saveTransactions(List<Transaction> transactions) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyTransactions,
      jsonEncode(transactions.map((t) => t.toJson()).toList()),
    );
  }

  Future<List<Transaction>> loadTransactions() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyTransactions);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((t) => Transaction.fromJson(t as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  // ---------------------------------------------------------------------------
  // Trust Scores
  // ---------------------------------------------------------------------------

  Future<void> saveTrustScores(List<TrustScore> scores) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyTrustScores,
      jsonEncode(scores.map((s) => s.toJson()).toList()),
    );
  }

  Future<List<TrustScore>> loadTrustScores() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyTrustScores);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((s) => TrustScore.fromJson(s as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }
}
