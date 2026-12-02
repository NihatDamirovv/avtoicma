import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'clubs.dart';
import 'chat.dart';
import 'common.dart';
import 'social.dart';
import 'market.dart';
import 'ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AvtoIcma());
}

class AvtoIcma extends StatefulWidget {
  const AvtoIcma({super.key, this.api});
  final Community? api;
  @override
  State<AvtoIcma> createState() => _AvtoIcmaState();
}

class _AvtoIcmaState extends State<AvtoIcma> {
  late final Community api = widget.api ?? Community();

  @override
  void initState() {
    super.initState();
    if (!api.ready) unawaited(api.restore());
  }

  @override
  void dispose() {
    if (widget.api == null) api.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: api,
    builder: (_, _) => MaterialApp(
      key: ValueKey(api.self),
      debugShowCheckedModeBanner: false,
      title: 'Avtoİcma',
      theme: ThemeData(
        fontFamily: 'Poppins',
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 18,
          ),
          labelStyle: const TextStyle(color: muted, fontSize: 13),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: stroke),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: stroke),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: forest, width: 1.5),
          ),
        ),
        dialogTheme: DialogThemeData(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
          titleTextStyle: const TextStyle(
            fontFamily: 'Poppins',
            color: forest,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        scaffoldBackgroundColor: paper,
        colorScheme: const ColorScheme.light(
          primary: forest,
          onPrimary: Colors.white,
          surface: Colors.white,
          onSurface: ink,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: paper,
          surfaceTintColor: Colors.transparent,
          systemOverlayStyle: SystemUiOverlayStyle.dark,
          titleTextStyle: TextStyle(
            fontFamily: 'Poppins',
            color: ink,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      home: !api.ready
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : api.me == null
          ? AuthScreen(api: api)
          : Home(api: api),
    ),
  );
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.api});
  final Community api;
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final first = TextEditingController();
  final last = TextEditingController();
  final pass = TextEditingController();
  bool register = false, busy = false, obscure = true;
  String? error;
  Community get api => widget.api;

  @override
  void dispose() {
    first.dispose();
    last.dispose();
    pass.dispose();
    super.dispose();
  }

  Future<void> configure() async {
    await serverDialog(context, api);
  }

  Future<void> submit() async {
    if (busy) return;
    if (api.endpoint == null) {
      await configure();
      if (!mounted || api.endpoint == null) return;
    }
    if (first.text.trim().isEmpty ||
        last.text.trim().isEmpty ||
        pass.text.length < 8) {
      setState(() => error = 'Adı, soyadı və ən az 8 simvollu şifrəni yaz.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await api.authenticate(
        register: register,
        first: first.text,
        last: last.text,
        password: pass.text,
      );
    } catch (exception) {
      if (mounted) setState(() => error = failureText(exception));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(23, 18, 23, 22),
            children: [
              Image.asset(
                'assets/avtoicma-logo.png',
                height: 220,
                fit: BoxFit.contain,
                semanticLabel: 'Avtoİcma — avtomobil icması',
              ),
              const SizedBox(height: 20),
              SectionTitle(register ? 'Hesab yarat' : 'Xoş gəlmisən'),
              const SizedBox(height: 7),
              const Text(
                'Klublar, söhbətlər və avtomobil icması',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              const SizedBox(height: 13),
              AutofillGroup(
                child: Column(
                  children: [
                    InputBox(
                      'Ad',
                      icon: Icons.person_outline,
                      controller: first,
                    ),
                    const SizedBox(height: 8),
                    InputBox(
                      'Soyad',
                      icon: Icons.badge_outlined,
                      controller: last,
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: pass,
                      obscureText: obscure,
                      autofillHints: register
                          ? [AutofillHints.newPassword]
                          : [AutofillHints.password],
                      onSubmitted: (_) => submit(),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: Colors.white,
                        labelText: 'Şifrə',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => obscure = !obscure),
                          tooltip: obscure
                              ? 'Şifrəni göstər'
                              : 'Şifrəni gizlət',
                          icon: Icon(
                            obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    error!,
                    style: const TextStyle(color: burnt, fontSize: 12),
                  ),
                ),
              const SizedBox(height: 11),
              if (busy)
                const Center(child: CircularProgressIndicator())
              else
                AppButton(
                  register ? 'Qeydiyyatdan keç' : 'Daxil ol',
                  onTap: submit,
                ),
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                        register = !register;
                        error = null;
                      }),
                child: Text(
                  register
                      ? 'Hesabın var? Daxil ol'
                      : 'Hesabın yoxdur? Qeydiyyatdan keç',
                ),
              ),
              Align(
                alignment: Alignment.center,
                child: TextButton.icon(
                  onPressed: busy ? null : configure,
                  icon: const Icon(Icons.dns_outlined, size: 16),
                  label: const Text('Server bağlantısı'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<void> serverDialog(BuildContext context, Community api) =>
    showDialog<void>(
      context: context,
      builder: (_) => _ServerDialog(api: api),
    );

class _ServerDialog extends StatefulWidget {
  const _ServerDialog({required this.api});
  final Community api;
  @override
  State<_ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<_ServerDialog> {
  late final input = TextEditingController(text: widget.api.endpointLabel);
  String? error;
  bool busy = false;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.setup(input.text);
      if (mounted) Navigator.pop(context);
    } catch (exception) {
      if (mounted) setState(() => error = failureText(exception));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Server bağlantısı'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InputBox(
          'https://server ünvanı',
          icon: Icons.link,
          controller: input,
          onSubmitted: (_) => save(),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              error!,
              style: const TextStyle(color: burnt, fontSize: 12),
            ),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Bağla'),
      ),
      if (busy)
        const CircularProgressIndicator()
      else
        AppButton('Qoşul', onTap: save),
    ],
  );
}

class Home extends StatefulWidget {
  const Home({super.key, required this.api});
  final Community api;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  Community get api => widget.api;
  int selected = 0;
  final known = <Object?>{};
  List<Json> notifications = [];
  bool foreground = true, loading = false, initialized = false;
  Timer? timer;
  StreamSubscription<Json>? events;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    api.push.addListener(_push);
    api.setForeground(true);
    events = api.events.listen((event) {
      if (event['kind'] == 'notification') unawaited(refreshAlerts());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => refreshAlerts());
    timer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (foreground) unawaited(refreshAlerts());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    api.push.removeListener(_push);
    api.setForeground(false);
    unawaited(events?.cancel());
    timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    api.setForeground(foreground);
    if (foreground) unawaited(refreshAlerts());
  }

  void _push() {
    unawaited(refreshAlerts());
  }

  Future<void> refreshAlerts() async {
    if (!mounted || loading) return;
    loading = true;
    try {
      final result = await api.list('/notifications');
      if (!mounted) return;
      final latest = result
          .where((item) => item['read'] != 1 && !known.contains(item['id']))
          .firstOrNull;
      known.addAll(result.map((item) => item['id']));
      setState(() => notifications = result);
      if (initialized && latest != null && foreground) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(j(latest, 'body')),
            action: SnackBarAction(label: 'Bax', onPressed: alerts),
          ),
        );
      }
      initialized = true;
    } catch (_) {
    } finally {
      loading = false;
    }
  }

  void alerts() async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => AlertsScreen(api: api)));
    if (mounted) unawaited(refreshAlerts());
  }

  void choose(int tab) => setState(() => selected = tab);
  final labels = const ['Lent', 'Klublar', 'Hissələr', 'Ustalar', 'Profil'];
  final icons = const [
    Icons.space_dashboard_outlined,
    Icons.groups_2_outlined,
    Icons.handyman_outlined,
    Icons.build_circle_outlined,
    Icons.person_outline_rounded,
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 15, 7),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: forest,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    Icons.directions_car_filled_rounded,
                    color: lime,
                    size: 23,
                  ),
                ),
                const SizedBox(width: 9),
                const Text(
                  'Avtoİcma',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 20,
                    letterSpacing: -.8,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Şəxsi mesajlar',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => InboxScreen(api: api),
                    ),
                  ),
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 21),
                ),
                IconButton(
                  tooltip: 'Bildirişlər',
                  onPressed: alerts,
                  icon: Badge(
                    isLabelVisible: notifications.any(
                      (item) => item['read'] != 1,
                    ),
                    child: const Icon(Icons.notifications_outlined, size: 22),
                  ),
                ),
                InkWell(
                  onTap: () => choose(4),
                  child: AccountAvatar(api: api, person: api.me!, size: 34),
                ),
              ],
            ),
          ),
          Expanded(
            child: switch (selected) {
              0 => FeedScreen(api: api, onClubs: () => choose(1)),
              1 => ClubsScreen(api: api),
              2 => DirectoryScreen(api: api, parts: true),
              3 => DirectoryScreen(api: api, parts: false),
              _ => ProfileScreen(
                api: api,
                onServer: () => serverDialog(context, api),
              ),
            },
          ),
        ],
      ),
    ),
    bottomNavigationBar: DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: stroke)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Semantics(
                  selected: selected == i,
                  child: InkWell(
                    onTap: () => choose(i),
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            height: 33,
                            width: 49,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selected == i ? lime : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              icons[i],
                              color: selected == i ? forest : muted,
                              size: 22,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            labels[i],
                            style: TextStyle(
                              fontSize: 10,
                              color: selected == i ? ink : muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
