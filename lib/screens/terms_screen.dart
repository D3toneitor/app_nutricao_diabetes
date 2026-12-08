import 'package:flutter/material.dart';
import '../theme.dart';

/// Termos de uso e política de privacidade (texto-modelo do projeto acadêmico).
class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  static const _sections = <(String, String)>[
    ('1. Sobre o Nutri+',
        'O Nutri+ é um aplicativo de apoio ao acompanhamento nutricional de pessoas com diabetes. Ele conecta o paciente à sua nutricionista para registro de refeições, glicemia, medicação e mensagens.'),
    ('2. Não substitui consulta',
        'As informações do aplicativo não substituem avaliação, diagnóstico ou tratamento feitos por profissionais de saúde. Em caso de mal-estar ou glicemia fora do esperado, procure atendimento.'),
    ('3. Cadastro',
        'O paciente só cria conta com um código de convite fornecido pela nutricionista. Você é responsável pela veracidade dos dados e pela guarda da sua senha.'),
    ('4. Dados coletados',
        'Coletamos nome, e-mail, telefone, data de nascimento, cidade, medidas, glicemia, refeições, medicação e mensagens, apenas para prestar o serviço.'),
    ('5. Compartilhamento',
        'Seus dados de saúde ficam visíveis somente para você e para a nutricionista que acompanha você. Não vendemos nem compartilhamos dados com terceiros.'),
    ('6. Segurança',
        'Os dados ficam em servidor com autenticação e regras de acesso por usuário. Nenhum sistema é totalmente imune a falhas, e fazemos o possível para protegê-los.'),
    ('7. Seus direitos (LGPD)',
        'Você pode corrigir seus dados em Perfil > Editar informações e pode excluir a conta a qualquer momento em Perfil > Excluir minha conta. A exclusão apaga seus dados do servidor.'),
    ('8. Alterações',
        'Estes termos podem ser atualizados. O uso continuado do app indica concordância com a versão vigente.'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Termos de uso e privacidade')),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(20), children: [
            const Text('Termos de uso e política de privacidade',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.deep)),
            const SizedBox(height: 4),
            const Text('Texto-modelo de projeto acadêmico. Revise antes de uso comercial.',
                style: TextStyle(fontSize: 12, color: AppColors.muted)),
            for (final s in _sections) ...[
              const SizedBox(height: 18),
              Text(s.$1, style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(s.$2, style: const TextStyle(height: 1.5)),
            ],
          ]),
        ),
      );
}
