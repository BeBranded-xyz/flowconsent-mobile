import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The visitor's decision. Everything is denied unless a valid choice says
/// otherwise.
@immutable
class ConsentDecision {
  const ConsentDecision({
    this.allowed = const {'functional': true},
    this.services = const {},
    this.reason = 'no_cookie',
    this.hasValidConsent = false,
    this.decidedAt,
    this.visitorId,
    this.configHash,
  });

  factory ConsentDecision.fromMap(Map<Object?, Object?> map) => ConsentDecision(
        allowed: _bools(map['allowed']),
        services: _bools(map['services']),
        reason: map['reason'] as String? ?? 'malformed',
        hasValidConsent: map['hasValidConsent'] as bool? ?? false,
        decidedAt: map['decidedAtMs'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(
                (map['decidedAtMs']! as num).toInt()),
        visitorId: map['visitorId'] as String?,
        configHash: map['configHash'] as String?,
      );

  /// By category: functional, analytics, marketing, preferences.
  final Map<String, bool> allowed;
  final Map<String, bool> services;

  /// `ok`, `no_cookie`, `malformed`, `legacy_format`, `expired`,
  /// `version_mismatch` or `gpc`.
  final String reason;
  final bool hasValidConsent;
  final DateTime? decidedAt;
  final String? visitorId;
  final String? configHash;

  /// `can('analytics')` or `can('google-analytics')`. Denied by default.
  bool can(String categoryOrServiceId) =>
      allowed[categoryOrServiceId] ?? services[categoryOrServiceId] ?? false;
}

/// The rule that applies where the visitor is, resolved by the server.
@immutable
class Jurisdiction {
  const Jurisdiction._(this._map);

  final Map<Object?, Object?> _map;
  String? get code => _map['code'] as String?;
  String? get country => _map['country'] as String?;
  String? get consentModel => _map['consentModel'] as String?;
  String? get regulation => _map['regulation'] as String?;
  bool get bannerRequired => _map['bannerRequired'] as bool? ?? true;
  int? get maxConsentDays => (_map['maxConsentDays'] as num?)?.toInt();

  /// Forced by `debugCountry`: never in production.
  bool get isDebug => _map['isDebug'] as bool? ?? false;
}

@immutable
class ConsentCategory {
  const ConsentCategory(this.id, this.label);
  final String id;
  final String label;
}

/// Texts, categories and legal link of the consent screen, in the device
/// language (Builder texts first, then built-in ones).
@immutable
class ConsentScreenContent {
  const ConsentScreenContent({
    required this.title,
    required this.description,
    required this.acceptAll,
    required this.rejectAll,
    required this.customize,
    required this.save,
    required this.privacyPolicy,
    required this.necessary,
    required this.categories,
    this.privacyPolicyUrl,
    this.companyName,
  });

  factory ConsentScreenContent.fromMap(Map<Object?, Object?> map) {
    String text(String key) => map[key] as String? ?? '';
    return ConsentScreenContent(
      title: text('title'),
      description: text('description'),
      acceptAll: text('acceptAll'),
      rejectAll: text('rejectAll'),
      customize: text('customize'),
      save: text('save'),
      privacyPolicy: text('privacyPolicy'),
      necessary: text('necessary'),
      categories: [
        for (final c in (map['categories'] as List? ?? const []).cast<Map>())
          ConsentCategory(c['id'] as String, c['label'] as String),
      ],
      privacyPolicyUrl: map['privacyPolicyUrl'] as String?,
      companyName: map['companyName'] as String?,
    );
  }

  final String title;
  final String description;
  final String acceptAll;
  final String rejectAll;
  final String customize;
  final String save;
  final String privacyPolicy;
  final String necessary;
  final List<ConsentCategory> categories;
  final String? privacyPolicyUrl;
  final String? companyName;
}

@immutable
class RemoteConfig {
  const RemoteConfig(
      {required this.screen, this.configHash, this.consentModel, this.jurisdiction});

  factory RemoteConfig.fromMap(Map<Object?, Object?> map) => RemoteConfig(
        configHash: map['configHash'] as String?,
        consentModel: map['consentModel'] as String?,
        jurisdiction: map['jurisdiction'] == null
            ? null
            : Jurisdiction._(map['jurisdiction']! as Map<Object?, Object?>),
        screen: ConsentScreenContent.fromMap(
            map['screen']! as Map<Object?, Object?>),
      );

  final String? configHash;
  final String? consentModel;
  final Jurisdiction? jurisdiction;
  final ConsentScreenContent screen;
}

/// Entry point. Call [configure] once at launch.
abstract final class FlowConsent {
  @visibleForTesting
  static const channel = MethodChannel('com.flowconsent/sdk');

  static final ValueNotifier<ConsentDecision> _decision =
      ValueNotifier(const ConsentDecision());

  /// Current decision, updated on every choice, withdrawal or reset.
  static ValueListenable<ConsentDecision> get decision => _decision;

  /// License code and Worker URL of your banner (FlowConsent app, Publish).
  static Future<ConsentDecision> configure(
      {required String licenseCode, required String workerUrl}) async {
    await channel.invokeMethod<void>(
        'configure', {'licenseCode': licenseCode, 'workerUrl': workerUrl});
    return readConsent();
  }

  /// Texts, jurisdiction and configuration version. Throws a
  /// [PlatformException] when the server cannot be reached.
  /// [debugCountry] (`DE`, `US-CA`) is for QA only.
  static Future<RemoteConfig> fetchRemoteConfig({String? debugCountry}) async {
    final map = await channel.invokeMapMethod<Object?, Object?>(
        'fetchRemoteConfig', {'debugCountry': debugCountry});
    // The configuration may have changed since the choice was made.
    await readConsent();
    return RemoteConfig.fromMap(map!);
  }

  static Future<ConsentDecision> readConsent() => _update('readConsent');

  /// Saves the choice and sends the proof (best effort, never blocking).
  static Future<ConsentDecision> setConsent({
    required bool analytics,
    required bool marketing,
    bool preferences = false,
    Map<String, bool> services = const {},
  }) =>
      _update('setConsent', {
        'analytics': analytics,
        'marketing': marketing,
        'preferences': preferences,
        'services': services,
      });

  /// Records a refusal and sends it as proof (GDPR art. 7(3)).
  static Future<ConsentDecision> withdrawConsent() =>
      _update('withdrawConsent');

  static Future<ConsentDecision> clearConsent() => _update('clearConsent');

  /// True without a valid choice, except where the law requires no banner.
  static Future<bool> shouldShowConsentScreen() async =>
      await channel.invokeMethod<bool>('shouldShowConsentScreen') ?? true;

  /// Map for Firebase `setConsent` (Consent Mode v2).
  static Future<Map<String, String>> googleConsentMap() async =>
      await channel.invokeMapMethod<String, String>('googleConsentMap') ??
      const {};

  /// Script to run at document start in a WebView, so that the web banner does
  /// not ask again. Null without a stored choice.
  static Future<String?> webViewBootstrapScript() =>
      channel.invokeMethod<String>('webViewBootstrapScript');

  /// Built-in texts, for when the remote configuration cannot be loaded.
  static Future<ConsentScreenContent> screenContent() async =>
      ConsentScreenContent.fromMap((await channel
          .invokeMapMethod<Object?, Object?>('screenContent'))!);

  /// iOS: ask for App Tracking Transparency only when this is true.
  static Future<bool> shouldRequestATT() async =>
      await channel.invokeMethod<bool>('shouldRequestATT') ?? false;

  /// iOS: call it when the visitor denies the ATT prompt.
  static Future<ConsentDecision> applyATTDenial() => _update('applyATTDenial');

  static Future<ConsentDecision> _update(String method,
      [Map<String, Object?>? arguments]) async {
    final map =
        await channel.invokeMapMethod<Object?, Object?>(method, arguments);
    return _decision.value = ConsentDecision.fromMap(map!);
  }

  static Map<String, bool> _bools(Object? value) => {
        for (final e in (value as Map? ?? const {}).entries)
          e.key as String: e.value == true,
      };
}

Map<String, bool> _bools(Object? value) => FlowConsent._bools(value);
