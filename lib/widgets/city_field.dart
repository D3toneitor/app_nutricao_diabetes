// city_field.dart
// Campo "Cidade, UF" com sugestões (API pública de municípios do IBGE).
// Sem internet, sugere as capitais.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class CityData {
  CityData._();
  static List<String>? _all;

  static const _capitais = [
    'Rio Branco, AC', 'Maceió, AL', 'Macapá, AP', 'Manaus, AM', 'Salvador, BA', 'Fortaleza, CE',
    'Brasília, DF', 'Vitória, ES', 'Goiânia, GO', 'São Luís, MA', 'Cuiabá, MT', 'Campo Grande, MS',
    'Belo Horizonte, MG', 'Belém, PA', 'João Pessoa, PB', 'Curitiba, PR', 'Recife, PE', 'Teresina, PI',
    'Rio de Janeiro, RJ', 'Natal, RN', 'Porto Alegre, RS', 'Porto Velho, RO', 'Boa Vista, RR',
    'Florianópolis, SC', 'São Paulo, SP', 'Aracaju, SE', 'Palmas, TO',
  ];

  static String _norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[áàâãä]'), 'a')
      .replaceAll(RegExp('[éèêë]'), 'e')
      .replaceAll(RegExp('[íìîï]'), 'i')
      .replaceAll(RegExp('[óòôõö]'), 'o')
      .replaceAll(RegExp('[úùûü]'), 'u')
      .replaceAll('ç', 'c');

  static Future<List<String>> _load() async {
    if (_all != null) return _all!;
    try {
      final r = await http
          .get(Uri.parse('https://servicodados.ibge.gov.br/api/v1/localidades/municipios'))
          .timeout(const Duration(seconds: 8));
      if (r.statusCode == 200) {
        final list = jsonDecode(utf8.decode(r.bodyBytes)) as List;
        _all = [
          for (final m in list)
            '${m['nome']}, ${m['microrregiao']?['mesorregiao']?['UF']?['sigla'] ?? m['regiao-imediata']?['regiao-intermediaria']?['UF']?['sigla'] ?? ''}',
        ];
        return _all!;
      }
    } catch (_) {}
    return _capitais;
  }

  /// Até 8 sugestões que começam com (ou contêm) [q].
  static Future<List<String>> search(String q) async {
    final n = _norm(q.trim());
    if (n.length < 2) return const [];
    final all = await _load();
    final starts = <String>[], has = <String>[];
    for (final c in all) {
      final x = _norm(c);
      if (x.startsWith(n)) {
        starts.add(c);
      } else if (x.contains(n)) {
        has.add(c);
      }
      if (starts.length >= 8) break;
    }
    return [...starts, ...has].take(8).toList();
  }
}

class CityField extends StatefulWidget {
  const CityField({super.key, required this.controller, this.validator, this.label = 'Cidade, estado'});
  final TextEditingController controller;
  final String? Function(String?)? validator;
  final String label;
  @override
  State<CityField> createState() => _CityFieldState();
}

class _CityFieldState extends State<CityField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  TextEditingController get controller => widget.controller;

  @override
  Widget build(BuildContext context) => RawAutocomplete<String>(
        textEditingController: controller,
        focusNode: _focus,
        optionsBuilder: (v) => CityData.search(v.text),
        onSelected: (s) => controller.text = s,
        fieldViewBuilder: (ctx, ctl, focus, onSubmit) => TextFormField(
          controller: ctl,
          focusNode: focus,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: 'Digite e escolha: São Paulo, SP',
            suffixIcon: const Icon(Icons.location_city_outlined, size: 18),
          ),
          validator: widget.validator,
        ),
        optionsViewBuilder: (ctx, onSelected, options) => Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260, maxWidth: 420),
              child: ListView(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                children: [
                  for (final o in options)
                    ListTile(dense: true, title: Text(o), onTap: () => onSelected(o)),
                ],
              ),
            ),
          ),
        ),
      );
}
