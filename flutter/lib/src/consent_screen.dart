import 'dart:async';

import 'package:flutter/material.dart';

import 'flowconsent.dart';

/// Ready-made consent screen. « Accept all » and « Reject all » are the same
/// button, at the same level; nothing is ticked in advance.
class FlowConsentScreen extends StatefulWidget {
  const FlowConsentScreen(
      {super.key, required this.content, this.onDone, this.onOpenPrivacyPolicy});

  final ConsentScreenContent content;
  final ValueChanged<ConsentDecision>? onDone;

  /// Opens the policy (for example with url_launcher). The address is shown as
  /// selectable text when omitted.
  final ValueChanged<String>? onOpenPrivacyPolicy;

  @override
  State<FlowConsentScreen> createState() => _FlowConsentScreenState();
}

class _FlowConsentScreenState extends State<FlowConsentScreen> {
  final Set<String> _granted = {};
  bool _customizing = false;
  bool _saving = false;

  Future<void> _save(Set<String> granted) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final decision = await FlowConsent.setConsent(
        analytics: granted.contains('analytics'),
        marketing: granted.contains('marketing'),
        preferences: granted.contains('preferences'),
      );
      widget.onDone?.call(decision);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.content;
    final url = c.privacyPolicyUrl;
    final open = widget.onOpenPrivacyPolicy;
    Widget choice(String label, Set<String> granted) => FilledButton(
        onPressed: _saving ? null : () => _save(granted), child: Text(label));
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
                header: true,
                child: Text(c.title,
                    style: Theme.of(context).textTheme.headlineSmall)),
            const SizedBox(height: 12),
            Text(c.description),
            if (url != null && open != null)
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                      onPressed: () => open(url), child: Text(c.privacyPolicy)))
            else if (url != null)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: SelectableText('${c.privacyPolicy}: $url')),
            if (_customizing) ...[
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(c.necessary),
                  value: true,
                  onChanged: null),
              for (final category in c.categories)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(category.label),
                  value: _granted.contains(category.id),
                  onChanged: (on) => setState(() => on
                      ? _granted.add(category.id)
                      : _granted.remove(category.id)),
                ),
            ],
            const SizedBox(height: 16),
            choice(c.acceptAll, {for (final x in c.categories) x.id}),
            const SizedBox(height: 8),
            choice(c.rejectAll, const {}),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _saving
                  ? null
                  : () => _customizing
                      ? _save(_granted)
                      : setState(() => _customizing = true),
              child: Text(_customizing ? c.save : c.customize),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows [FlowConsentScreen] above [child] at launch, only where the law
/// requires it. Leaving the app or pressing « back » is not a choice.
class FlowConsentGate extends StatefulWidget {
  const FlowConsentGate(
      {super.key,
      required this.child,
      this.debugCountry,
      this.onDone,
      this.onOpenPrivacyPolicy});

  final Widget child;
  final String? debugCountry;
  final ValueChanged<ConsentDecision>? onDone;
  final ValueChanged<String>? onOpenPrivacyPolicy;

  @override
  State<FlowConsentGate> createState() => _FlowConsentGateState();
}

class _FlowConsentGateState extends State<FlowConsentGate> {
  ConsentScreenContent? _content;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    ConsentScreenContent? content;
    try {
      content = (await FlowConsent.fetchRemoteConfig(
              debugCountry: widget.debugCountry))
          .screen;
    } on Exception {
      // Server unreachable: ask anyway, with the built-in texts.
    }
    if (!await FlowConsent.shouldShowConsentScreen()) return;
    content ??= await FlowConsent.screenContent();
    if (mounted) setState(() => _content = content);
  }

  @override
  Widget build(BuildContext context) {
    final content = _content;
    return Stack(children: [
      ExcludeFocus(
          excluding: content != null,
          child: ExcludeSemantics(
              excluding: content != null, child: widget.child)),
      if (content != null) ...[
        const Positioned.fill(
            child: ModalBarrier(dismissible: false, color: Colors.black54)),
        Align(
          alignment: Alignment.bottomCenter,
          child: PopScope(
            canPop: false,
            child: Material(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(20)),
              clipBehavior: Clip.antiAlias,
              child: FlowConsentScreen(
                content: content,
                onOpenPrivacyPolicy: widget.onOpenPrivacyPolicy,
                onDone: (decision) {
                  setState(() => _content = null);
                  widget.onDone?.call(decision);
                },
              ),
            ),
          ),
        ),
      ],
    ]);
  }
}
