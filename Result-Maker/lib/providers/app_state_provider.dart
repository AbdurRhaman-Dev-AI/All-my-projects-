import 'package:flutter/foundation.dart';

import '../core/services/security_service.dart';
import '../data/models/school_profile.dart';
import '../data/repositories/settings_repository.dart';

class AppStateProvider extends ChangeNotifier {
  bool _initialized = false;
  bool _isBn = true;
  int _activeYear = DateTime.now().year;
  bool _onboardingDone = false;
  bool _pinEnabled = false;
  bool _biometricEnabled = false;
  bool _isLocked = false;
  int _dataRevision = 0;

  SchoolProfile _schoolProfile = const SchoolProfile(
    nameBn: 'আদর্শ বিদ্যালয়',
    nameEn: 'Model School',
  );

  bool get initialized => _initialized;
  bool get isBn => _isBn;
  int get activeYear => _activeYear;
  bool get onboardingDone => _onboardingDone;
  bool get pinEnabled => _pinEnabled;
  bool get biometricEnabled => _biometricEnabled;
  bool get isLocked => _isLocked;
  int get dataRevision => _dataRevision;
  SchoolProfile get schoolProfile => _schoolProfile;

  Future<void> init() async {
    if (_initialized) return;
    final settings = SettingsRepository.instance;
    final lang = await settings.getSetting('language');
    final yearStr = await settings.getSetting('active_year');
    final onboardStr = await settings.getSetting('onboarding_done');
    _schoolProfile = await settings.getSchoolProfile();

    _isBn = lang != 'en';
    _activeYear = int.tryParse(yearStr ?? '') ?? DateTime.now().year;
    _onboardingDone = onboardStr == 'true';
    _pinEnabled = await SecurityService.instance.isPinEnabled();
    _biometricEnabled = await SecurityService.instance.isBiometricEnabled();
    _isLocked = _pinEnabled;
    _initialized = true;
    notifyListeners();
  }

  Future<void> reloadAll() async {
    final settings = SettingsRepository.instance;
    final lang = await settings.getSetting('language');
    final yearStr = await settings.getSetting('active_year');
    _schoolProfile = await settings.getSchoolProfile();
    _isBn = lang != 'en';
    _activeYear = int.tryParse(yearStr ?? '') ?? DateTime.now().year;
    _pinEnabled = await SecurityService.instance.isPinEnabled();
    _biometricEnabled = await SecurityService.instance.isBiometricEnabled();
    _dataRevision++;
    notifyListeners();
  }

  Future<void> toggleLanguage() async {
    await setLanguage(!_isBn);
  }

  Future<void> setLanguage(bool bengali) async {
    _isBn = bengali;
    await SettingsRepository.instance.setSetting('language', bengali ? 'bn' : 'en');
    notifyListeners();
  }

  Future<void> setActiveYear(int year) async {
    _activeYear = year;
    await SettingsRepository.instance.setSetting('active_year', year.toString());
    _dataRevision++;
    notifyListeners();
  }

  Future<void> updateSchoolProfile(SchoolProfile profile) async {
    await SettingsRepository.instance.saveSchoolProfile(profile);
    _schoolProfile = profile;
    notifyListeners();
  }

  Future<void> completeOnboarding() async {
    _onboardingDone = true;
    await SettingsRepository.instance.setSetting('onboarding_done', 'true');
    notifyListeners();
  }

  void unlockApp() {
    _isLocked = false;
    notifyListeners();
  }

  void lockApp() {
    if (_pinEnabled) {
      _isLocked = true;
      notifyListeners();
    }
  }

  Future<void> refreshSecurityFlags() async {
    _pinEnabled = await SecurityService.instance.isPinEnabled();
    _biometricEnabled = await SecurityService.instance.isBiometricEnabled();
    if (!_pinEnabled) _isLocked = false;
    notifyListeners();
  }

  void notifyDataChanged() {
    _dataRevision++;
    notifyListeners();
  }
}
