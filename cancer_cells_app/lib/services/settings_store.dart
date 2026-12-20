import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';

/// Persists the NVIDIA VLM settings (API key, model, base URL) on the device.
class SettingsStore extends ChangeNotifier {
  static const String _apiKeyPref = 'nvidia_api_key';
  static const String _modelPref = 'nvidia_model';
  static const String _baseUrlPref = 'nvidia_base_url';

  String _apiKey = '';
  String _model = AppConfig.nvidiaDefaultModel;
  String _baseUrl = AppConfig.nvidiaApiBaseUrl;

  String get apiKey => _apiKey;
  String get model => _model;
  String get baseUrl => _baseUrl;
  bool get hasApiKey => _apiKey.trim().isNotEmpty;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final storedKey = prefs.getString(_apiKeyPref);
      _apiKey = storedKey ?? AppConfig.nvidiaApiKeyFromEnvironment.trim();
      _model = prefs.getString(_modelPref) ?? AppConfig.nvidiaDefaultModel;
      _baseUrl = prefs.getString(_baseUrlPref) ?? AppConfig.nvidiaApiBaseUrl;
    } catch (_) {
      // Storage unavailable — fall back to defaults.
      _apiKey = AppConfig.nvidiaApiKeyFromEnvironment.trim();
      _model = AppConfig.nvidiaDefaultModel;
      _baseUrl = AppConfig.nvidiaApiBaseUrl;
    }
    notifyListeners();
  }

  Future<void> save({
    required String apiKey,
    required String model,
    required String baseUrl,
  }) async {
    _apiKey = apiKey.trim();
    _model = model.trim().isEmpty ? AppConfig.nvidiaDefaultModel : model.trim();
    _baseUrl = baseUrl.trim().isEmpty ? AppConfig.nvidiaApiBaseUrl : baseUrl.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_apiKeyPref, _apiKey);
    await prefs.setString(_modelPref, _model);
    await prefs.setString(_baseUrlPref, _baseUrl);
    notifyListeners();
  }
}
