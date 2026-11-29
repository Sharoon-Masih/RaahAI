// lib/core/providers/dashboard_provider.dart

import 'package:flutter/material.dart';
import '../models/dashboard_summary.dart';
import '../services/case_service.dart';

class DashboardProvider extends ChangeNotifier {
  final CaseService _caseService;

  DashboardProvider({CaseService? caseService}) : _caseService = caseService ?? CaseService();

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  DashboardSummary? _summary;
  DashboardSummary? get summary => _summary;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  // Fetch summary from API
  Future<void> fetchSummary() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Ensure the NGO ID is present – otherwise the backend will reject the request.
      // ApiService will automatically add the header from secure storage, but we give a clearer
      // client‑side message if it is missing.
      // The storage read is asynchronous, so we simply attempt the call and translate a 400/401.
      final data = await _caseService.getDashboardSummary();
      _summary = DashboardSummary.fromJson(data);
    } catch (e) {
      // Provide a friendly error if authentication headers are missing.
      if (e.toString().contains('Missing') || e.toString().contains('401') || e.toString().contains('400')) {
        _errorMessage = 'Authentication required – please log in.';
      } else {
        _errorMessage = e.toString();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
