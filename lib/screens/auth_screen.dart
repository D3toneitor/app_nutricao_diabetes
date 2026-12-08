import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../auth_service.dart';
import '../widgets/city_field.dart';
import 'terms_screen.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.state});
  final AppState state;
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _key = GlobalKey<FormState>();
  bool creating = false;
  final name = TextEditingController();
  final email = TextEditingController();
  final phone = TextEditingController();
  final birth = TextEditingController();
  final city = TextEditingController();
  final password = TextEditingController();
  final inviteCode = TextEditingController();
  String role = 'patient';
  bool terms = false;
  bool loading = false;

  @override
  void initState() {
    super.initState();
    // link do convite: https://site/?convite=ABC123 abre o cadastro com o código
    final c = (Uri.base.queryParameters['convite'] ?? '').trim().toUpperCase();
    if (RegExp(r'^[A-Z0-9]{6}$').hasMatch(c)) {
      creating = true;
      role = 'patient';
      inviteCode.text = c;
    }
  }

  void _openTerms() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TermsScreen()));

  @override
  void dispose() {
    for (final c in [name, email, phone, birth, city, password, inviteCode]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? v) =>
      (v ?? '').trim().isEmpty ? 'Obrigatório' : null;

  Future<void> _pickBirth() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 30),
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (d != null) {
      birth.text =
          '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    }
  }

  Future<void> _submit() async {
    if (!_key.currentState!.validate()) return;
    if (creating && !terms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Aceite os termos de uso para continuar.'),
        ),
      );
      return;
    }
    final r = role == 'nutritionist' ? Role.nutritionist : Role.patient;
    widget.state.notice = null;
    setState(() => loading = true);
    final AuthResult res = creating
        ? await widget.state.signUp(
            r,
            name: name.text.trim(),
            email: email.text.trim(),
            password: password.text,
            phone: phone.text,
            birthDate: birth.text,
            city: city.text.trim(),
            inviteCode: inviteCode.text,
          )
        : await widget.state.signIn(
            email: email.text.trim(),
            password: password.text,
            fallbackRole: r,
          );
    if (!mounted) return; // login deu certo: a tela já foi trocada
    setState(() => loading = false);
    final msg = res.message;
    if (msg != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
    if (res.ok && res.needsConfirmation) setState(() => creating = false);
  }

  void _forgot() {
    final ctl = TextEditingController(text: email.text.trim());
    final newPw = TextEditingController();
    final newPw2 = TextEditingController();
    final formKey = GlobalKey<FormState>();
    var sent = false;
    var sending = false;
    String? err;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(sent ? 'Senha alterada' : 'Esqueceu a senha?'),
          content: sent
              ? const Text('Pronto! Entre com o e-mail e a nova senha.')
              : Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Informe o e-mail da conta e a nova senha.'),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: ctl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(labelText: 'E-mail', hintText: 'voce@email.com'),
                          validator: (v) => (v ?? '').contains('@') ? null : 'Informe um e-mail válido',
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: newPw,
                          obscureText: true,
                          decoration: const InputDecoration(labelText: 'Nova senha', hintText: 'Mínimo de 6 caracteres'),
                          validator: (v) => (v ?? '').length >= 6 ? null : 'Mínimo de 6 caracteres',
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: newPw2,
                          obscureText: true,
                          decoration: const InputDecoration(labelText: 'Repita a nova senha'),
                          validator: (v) => v == newPw.text ? null : 'As senhas não são iguais',
                        ),
                        if (err != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(err!, style: const TextStyle(fontSize: 12, color: AppColors.danger)),
                          ),
                      ],
                    ),
                  ),
                ),
          actions: [
            if (sent)
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Entendi'),
              )
            else ...[
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: sending
                    ? null
                    : () async {
                        if (!formKey.currentState!.validate()) return;
                        setD(() { sending = true; err = null; });
                        final r = await widget.state.requestPasswordReset(ctl.text.trim(), newPw.text);
                        setD(() {
                          sending = false;
                          if (r.ok) { sent = true; password.clear(); } else { err = r.message; }
                        });
                      },
                child: Text(sending ? 'Salvando...' : 'Trocar senha'),
              ),
            ],
          ],
        ),
      ),
    ).whenComplete(() { ctl.dispose(); newPw.dispose(); newPw2.dispose(); });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: SafeArea(
      child: SingleChildScrollView(
        child: Column(
          children: [
            _hero(),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 26, 22, 36),
              child: _form(),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _hero() => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFF3F7D7), Color(0xFFDCE8A7), AppColors.leaf],
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.teal,
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(Icons.water_drop, color: Colors.white),
            ),
            const SizedBox(width: 12),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Nutri+',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.deep,
                  ),
                ),
                Text(
                  'SAÚDE & NUTRIÇÃO',
                  style: TextStyle(
                    fontSize: 8,
                    letterSpacing: 1.4,
                    color: Color(0xFF71814D),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 36),
        const Eyebrow('Cuidado conectado'),
        const SizedBox(height: 8),
        const Text(
          'Equilíbrio para cuidar da sua saúde todos os dias.',
          style: TextStyle(
            fontSize: 30,
            height: 1.1,
            fontWeight: FontWeight.w800,
            color: AppColors.deep,
            letterSpacing: -1,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Acompanhe sua alimentação, glicemia e orientações profissionais em um só lugar.',
          style: TextStyle(fontSize: 14, height: 1.6, color: Color(0xFF657343)),
        ),
      ],
    ),
  );

  Widget _gap() => const SizedBox(height: 14);

  Widget _noticeBox() => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 18),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.danger.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      widget.state.notice!,
      style: const TextStyle(fontSize: 12, color: AppColors.danger),
    ),
  );

  Widget _form() => Form(
    key: _key,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.state.notice != null) _noticeBox(),
        Eyebrow(creating ? 'Comece agora' : 'Bem-vindo de volta'),
        const SizedBox(height: 6),
        Text(
          creating ? 'Crie sua conta' : 'Entre na sua conta',
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: AppColors.deep,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          creating
              ? 'Preencha seus dados para acessar o Nutri+.'
              : 'Use seus dados para continuar seu acompanhamento.',
          style: const TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 22),
        if (creating) ...[
          TextFormField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome completo'),
            validator: _required,
          ),
          _gap(),
        ],
        TextFormField(
          controller: email,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'E-mail',
            hintText: 'voce@email.com',
          ),
          validator: (v) =>
              (v ?? '').contains('@') ? null : 'Informe um e-mail válido',
        ),
        _gap(),
        if (creating) ...[
          TextFormField(
            controller: phone,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              PhoneFormatter(),
            ],
            decoration: const InputDecoration(
              labelText: 'Telefone',
              hintText: '(11) 99999-9999',
            ),
            validator: (v) => phoneIsValid(v ?? '') ? null : 'Informe o telefone com DDD',
          ),
          _gap(),
          TextFormField(
            controller: birth,
            readOnly: true,
            onTap: _pickBirth,
            decoration: const InputDecoration(
              labelText: 'Data de nascimento',
              suffixIcon: Icon(Icons.calendar_today_outlined, size: 18),
            ),
            validator: _required,
          ),
          _gap(),
          CityField(controller: city, validator: _required),
          _gap(),
        ],
        TextFormField(
          controller: password,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Senha',
            hintText: 'Mínimo de 6 caracteres',
          ),
          validator: (v) =>
              (v ?? '').length >= 6 ? null : 'Mínimo de 6 caracteres',
        ),
        if (!creating)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _forgot,
              child: const Text('Esqueceu a senha?'),
            ),
          ),
        _gap(),
        DropdownButtonFormField<String>(
          initialValue: role,
          decoration: const InputDecoration(labelText: 'Tipo de acesso'),
          items: const [
            DropdownMenuItem(value: 'patient', child: Text('Paciente')),
            DropdownMenuItem(
              value: 'nutritionist',
              child: Text('Nutricionista'),
            ),
          ],
          onChanged: (v) => setState(() => role = v ?? role),
        ),
        if (creating && role == 'patient') ...[
          _gap(),
          TextFormField(
            controller: inviteCode,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
              LengthLimitingTextInputFormatter(6),
            ],
            decoration: const InputDecoration(
              labelText: 'Código de convite',
              hintText: 'Ex.: K7M2QX',
              helperText:
                  'Peça o código de 6 letras ou números à sua nutricionista.',
            ),
            validator: (v) =>
                !AuthService.enabled ||
                    RegExp(r'^[A-Za-z0-9]{6}$').hasMatch((v ?? '').trim())
                ? null
                : 'Informe o código de 6 caracteres',
          ),
        ],
        if (creating)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: terms,
            onChanged: (v) => setState(() => terms = v ?? false),
            title: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Li e aceito os ', style: TextStyle(fontSize: 12)),
                InkWell(
                  onTap: _openTerms,
                  child: const Text('termos de uso',
                      style: TextStyle(fontSize: 12, color: AppColors.teal, fontWeight: FontWeight.w700, decoration: TextDecoration.underline)),
                ),
                const Text(' e a ', style: TextStyle(fontSize: 12)),
                InkWell(
                  onTap: _openTerms,
                  child: const Text('política de privacidade',
                      style: TextStyle(fontSize: 12, color: AppColors.teal, fontWeight: FontWeight.w700, decoration: TextDecoration.underline)),
                ),
                const Text('.', style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: loading ? null : _submit,
            child: loading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(creating ? 'Criar conta' : 'Entrar'),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              creating ? 'Já possui uma conta?' : 'Ainda não possui uma conta?',
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
            TextButton(
              onPressed: () => setState(() {
                creating = !creating;
                _key.currentState?.reset();
              }),
              child: Text(creating ? 'Entrar' : 'Criar conta'),
            ),
          ],
        ),
      ],
    ),
  );
}
