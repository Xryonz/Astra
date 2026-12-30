import 'package:flutter/widgets.dart';

import 'tokens.dart';

enum FamiliaDeTema { neutro, quente, frio }

@immutable
class TemaPredefinido {
  const TemaPredefinido({
    required this.id,
    required this.nome,
    required this.frase,
    required this.destaque,
    required this.fundo,
    required this.familia,
  });

  final String id;
  final String nome;
  final String frase;
  final String destaque;
  final String fundo;
  final FamiliaDeTema familia;
}

const destaqueDeFabrica = 'neutral-white';
const fundoDeFabrica = 'neutral-black';

Color corDoDestaque(String? id) => Destaques.porId[id] ?? Destaques.porId[destaqueDeFabrica]!;

CoresDoFundo coresDoFundo(String? id) => Fundos.porId[id] ?? Fundos.porId[fundoDeFabrica]!;

const temasPredefinidos = <TemaPredefinido>[
  TemaPredefinido(
    id: 'preto-e-branco',
    nome: 'Preto e branco',
    frase: 'Branco sobre preto',
    destaque: 'neutral-white',
    fundo: 'neutral-black',
    familia: FamiliaDeTema.neutro,
  ),
  TemaPredefinido(
    id: 'obsidian',
    nome: 'Obsidiana',
    frase: 'Prata fria + void',
    destaque: 'white',
    fundo: 'void',
    familia: FamiliaDeTema.neutro,
  ),
  TemaPredefinido(
    id: 'solar',
    nome: 'Solar',
    frase: 'Âmbar editorial',
    destaque: 'gold',
    fundo: 'void',
    familia: FamiliaDeTema.quente,
  ),
  TemaPredefinido(
    id: 'nebula',
    nome: 'Nebulosa',
    frase: 'Violeta cósmica',
    destaque: 'violet',
    fundo: 'navy',
    familia: FamiliaDeTema.frio,
  ),
  TemaPredefinido(
    id: 'aurora',
    nome: 'Aurora',
    frase: 'Ciano + floresta',
    destaque: 'teal',
    fundo: 'forest',
    familia: FamiliaDeTema.frio,
  ),
  TemaPredefinido(
    id: 'eclipse',
    nome: 'Eclipse',
    frase: 'Carmim sobre vinho',
    destaque: 'crimson',
    fundo: 'wine',
    familia: FamiliaDeTema.quente,
  ),
  TemaPredefinido(
    id: 'meridian',
    nome: 'Meridiano',
    frase: 'Esmeralda + carvão',
    destaque: 'emerald',
    fundo: 'dark',
    familia: FamiliaDeTema.frio,
  ),
  TemaPredefinido(
    id: 'amoled',
    nome: 'AMOLED',
    frase: 'Prata em preto puro',
    destaque: 'white',
    fundo: 'pure-black',
    familia: FamiliaDeTema.neutro,
  ),
  TemaPredefinido(
    id: 'nortada',
    nome: 'Nortada',
    frase: 'Ardósia no gelo',
    destaque: 'slate',
    fundo: 'arctic',
    familia: FamiliaDeTema.neutro,
  ),
  TemaPredefinido(
    id: 'terracota',
    nome: 'Terracota',
    frase: 'Cobre sobre terra',
    destaque: 'copper',
    fundo: 'clay',
    familia: FamiliaDeTema.quente,
  ),
  TemaPredefinido(
    id: 'equinocio',
    nome: 'Equinócio',
    frase: 'Índigo de cidade',
    destaque: 'indigo',
    fundo: 'indigo-night',
    familia: FamiliaDeTema.frio,
  ),
  TemaPredefinido(
    id: 'penumbra',
    nome: 'Penumbra',
    frase: 'Lilás abafado',
    destaque: 'lilac',
    fundo: 'mauve',
    familia: FamiliaDeTema.frio,
  ),
  TemaPredefinido(
    id: 'maresia',
    nome: 'Maresia',
    frase: 'Ciano + petróleo',
    destaque: 'teal',
    fundo: 'petrol',
    familia: FamiliaDeTema.frio,
  ),
  TemaPredefinido(
    id: 'musgo',
    nome: 'Musgo',
    frase: 'Salva + oliva',
    destaque: 'sage',
    fundo: 'olive',
    familia: FamiliaDeTema.frio,
  ),
  TemaPredefinido(
    id: 'poeira',
    nome: 'Poeira Estelar',
    frase: 'Violeta em bruma',
    destaque: 'violet',
    fundo: 'haze',
    familia: FamiliaDeTema.frio,
  ),
  TemaPredefinido(
    id: 'vespera',
    nome: 'Véspera',
    frase: 'Cobalto discreto',
    destaque: 'cobalt',
    fundo: 'lead',
    familia: FamiliaDeTema.neutro,
  ),
];
