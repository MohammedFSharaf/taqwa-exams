part of 'sheikh.dart';

// ===================== دخول الشيخ (نموذج داخل شاشة الدخول) =====================
class SheikhLoginForm extends StatefulWidget {
  const SheikhLoginForm({super.key});

  @override
  State<SheikhLoginForm> createState() => _SheikhLoginFormState();
}

class _SheikhLoginFormState extends State<SheikhLoginForm> {
  String? _id = Repo.I.sheikhId;
  final _pin = TextEditingController();
  String? _error;

  bool _autoBio = false, _bioAvail = false, _bioWant = false, _showPin = false, _busy = false;

  @override
  void initState() {
    super.initState();
    Bio.available().then((v) {
      if (mounted) setState(() => _bioAvail = v);
    });
  }

  Future<void> _login(List<Map<String, dynamic>> list) async {
    final sh = list.where((x) => x['id'] == _id).toList();
    if (sh.isEmpty) {
      setState(() => _error = 'اختر اسمك');
      return;
    }
    final pin = _pin.text.trim();
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await sheikhLogin(_id!, pin, legacyPin: sh.first['pin']?.toString(), name: sh.first['name']?.toString());
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    if (Bio.sheikhId != null || (_bioAvail && _bioWant)) await Bio.setSheikh(_id, pin);
    if (!mounted) return;
    _enter(sh.first);
  }

  /// الدخول بالبصمة للشيخ
  Future<void> _bioLogin(List<Map<String, dynamic>> list) async {
    if (!await Bio.auth() || !mounted) return;
    final sh = list.where((x) => x['id'] == Bio.sheikhId).toList();
    String? err = sh.isEmpty ? 'x' : null;
    if (sh.isNotEmpty) {
      setState(() => _busy = true);
      err = await sheikhLogin(Bio.sheikhId!, Bio.sheikhPin ?? '',
          legacyPin: sh.first['pin']?.toString(), name: sh.first['name']?.toString());
      if (!mounted) return;
      setState(() => _busy = false);
    }
    if (err != null && err.startsWith('لا يوجد اتصال')) {
      setState(() {
        _showPin = true;
        _error = err;
      });
      return;
    }
    if (err != null) {
      await Bio.setSheikh(null, null);
      setState(() {
        _showPin = true;
        _error = 'تغيّر رمز الدخول — أدخله مرة واحدة لإعادة تفعيل البصمة';
      });
      return;
    }
    _id = Bio.sheikhId;
    _enter(sh.first);
  }

  void _enter(Map<String, dynamic> sheikh) {
    Repo.I.setSheikhId(_id);
    Repo.I.setLastRole('sheikh');
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => SheikhHomeScreen(sheikh: sheikh)),
      (r) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Halaqa>>(
      stream: Repo.I.halaqat(),
      builder: (context, hs) {
        final hNames = {for (final h in hs.data ?? <Halaqa>[]) h.id: h.name};
        return StreamBuilder<List<Map<String, dynamic>>>(
          stream: Repo.I.sheikhs(),
          builder: (context, snap) {
            final list = [...(snap.data ?? <Map<String, dynamic>>[])]
              ..sort((a, b) => (a['name'] ?? '').toString().compareTo((b['name'] ?? '').toString()));
            if (list.isEmpty) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  snap.connectionState == ConnectionState.waiting
                      ? 'جارٍ التحميل...'
                      : 'لا توجد حسابات مشايخ — تضيفها الإدارة من لوحة الإدارة.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey),
                ),
              );
            }
            final valid = list.any((x) => x['id'] == _id) ? _id : null;
            final bioOn = Bio.sheikhId != null && list.any((x) => x['id'] == Bio.sheikhId);
            if (bioOn && !_autoBio) {
              _autoBio = true;
              WidgetsBinding.instance.addPostFrameCallback((_) => _bioLogin(list));
            }
            if (bioOn && !_showPin) {
              final me = list.firstWhere((x) => x['id'] == Bio.sheikhId);
              return Column(children: [
                Text('${me['name'] ?? ''}', style: TextStyle(color: context.sub, fontWeight: FontWeight.w700)),
                BioPad(
                  onTap: () => _bioLogin(list),
                  passText: 'الدخول برمز الدخول',
                  onPassword: () => setState(() => _showPin = true),
                ),
              ]);
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  value: valid,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'اسم الشيخ'),
                  items: [
                    for (final x in list)
                      DropdownMenuItem(
                        value: x['id'] as String,
                        child: Text('${x['name'] ?? ''} — ${hNames[x['halaqaId']] ?? ''}'),
                      ),
                  ],
                  onChanged: (v) => setState(() => _id = v),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _pin,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(labelText: 'رمز الدخول', prefixIcon: Icon(Symbols.lock_rounded)),
                  onSubmitted: (_) => _login(list),
                ),
                if (_bioAvail && Bio.sheikhId == null)
                  BioCheck(value: _bioWant, onChanged: (v) => setState(() => _bioWant = v)),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: context.badFg, fontWeight: FontWeight.w700)),
                  ),
                const SizedBox(height: 18),
                _busy
                    ? const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator()))
                    : BigButton(icon: Symbols.login_rounded, text: 'دخول', onPressed: () => _login(list), gold: true),
              ],
            );
          },
        );
      },
    );
  }
}
