import 'package:flutter/material.dart';
import 'package:mes_taches/donnees/depot_taches.dart';
import 'package:mes_taches/donnees/erreurs.dart';
import 'package:mes_taches/etat/taches_vm.dart';
import 'package:mes_taches/main.dart';
import 'package:mes_taches/modele/taches.dart';
import 'package:provider/provider.dart';

/// Les six tâches de référence du TP 1 / serveur REST local, typées en Dart.
List<Tache> creerTachesReference() => [
  Tache(
    id: 't1',
    titre: 'Installer Flutter',
    priorite: Priorite.haute,
    faite: true,
  ),
  Tache(
    id: 't2',
    titre: 'Relire le CM 01',
    priorite: Priorite.normale,
    note: 'records, patterns, classes scellées',
    faite: false,
  ),
  Tache(
    id: 't3',
    titre: 'Faire les courses',
    priorite: Priorite.basse,
    note: 'pain, lait, café',
    faite: false,
  ),
  Tache(
    id: 't4',
    titre: 'Appeler le dentiste',
    priorite: Priorite.normale,
    echeance: Echeance.date(DateTime(2026, 11, 20)),
    faite: false,
  ),
  Tache(
    id: 't5',
    titre: 'Renouveler le passeport',
    priorite: Priorite.haute,
    echeance: Echeance.date(DateTime(2027, 1, 15)),
    faite: false,
  ),
  Tache(
    id: 't6',
    titre: 'Rendre la convention de stage',
    priorite: Priorite.normale,
    echeance: Echeance.date(DateTime(2026, 11, 2)),
    faite: false,
  ),
];

/// Faux dépôt en mémoire implémentant [DepotTaches], sans HTTP ni réseau.
///
/// Permet de piloter finement les succès, délais (`Completer`) et erreurs
/// typées pour tester le ViewModel et les écrans de manière déterministe.
class FauxDepot implements DepotTaches {
  FauxDepot({List<Tache>? initiales})
    : _stock = List<Tache>.from(initiales ?? creerTachesReference());

  final List<Tache> _stock;
  int _prochainNumeroId = 7;

  /// Remplaçable dans un test pour contrôler finement la lecture (`Completer`, erreurs…).
  Future<List<Tache>> Function()? surLireTaches;

  /// Remplaçable dans un test pour contrôler la création (`POST`).
  Future<Tache> Function({
    required String titre,
    required Priorite priorite,
    required Echeance echeance,
    String? note,
  })?
  surCreerTache;

  /// Remplaçable dans un test pour contrôler le remplacement (`PUT`).
  Future<Tache> Function(Tache tache)? surRemplacerTache;

  /// Remplaçable dans un test pour contrôler la suppression (`DELETE`).
  Future<void> Function(String id)? surSupprimerTache;

  ErreurTaches? erreurLecture;
  ErreurTaches? erreurCreation;
  ErreurTaches? erreurRemplacement;
  ErreurTaches? erreurSuppression;

  int appelsLecture = 0;
  int appelsCreation = 0;
  int appelsRemplacement = 0;
  int appelsSuppression = 0;

  List<Tache> get stockCourant => List<Tache>.unmodifiable(_stock);

  @override
  Future<List<Tache>> lireTaches() async {
    appelsLecture++;
    if (surLireTaches != null) {
      return surLireTaches!();
    }
    if (erreurLecture != null) {
      throw erreurLecture!;
    }
    return List<Tache>.from(_stock);
  }

  @override
  Future<Tache> creerTache({
    required String titre,
    Priorite priorite = Priorite.normale,
    Echeance echeance = const Echeance.aucune(),
    String? note,
  }) async {
    appelsCreation++;
    if (surCreerTache != null) {
      return surCreerTache!(
        titre: titre,
        priorite: priorite,
        echeance: echeance,
        note: note,
      );
    }
    if (erreurCreation != null) {
      throw erreurCreation!;
    }
    final id = 't${_prochainNumeroId++}';
    final creee = Tache(
      id: id,
      titre: titre,
      priorite: priorite,
      echeance: echeance,
      note: note,
      faite: false,
    );
    _stock.add(creee);
    return creee;
  }

  @override
  Future<Tache> remplacerTache(Tache tache) async {
    appelsRemplacement++;
    if (surRemplacerTache != null) {
      return surRemplacerTache!(tache);
    }
    if (erreurRemplacement != null) {
      throw erreurRemplacement!;
    }
    final index = _stock.indexWhere((t) => t.id == tache.id);
    if (index == -1) {
      throw ErreurRefus(404, 'tâche introuvable : ${tache.id}');
    }
    _stock[index] = tache;
    return tache;
  }

  @override
  Future<void> supprimerTache(String id) async {
    appelsSuppression++;
    if (surSupprimerTache != null) {
      return surSupprimerTache!(id);
    }
    if (erreurSuppression != null) {
      throw erreurSuppression!;
    }
    final index = _stock.indexWhere((t) => t.id == id);
    if (index == -1) {
      throw ErreurRefus(404, 'tâche introuvable : $id');
    }
    _stock.removeAt(index);
  }
}

/// Construit l'application complète branchée sur un [FauxDepot], selon la
/// même injection `MultiProvider` que `main()`.
Widget construireApplicationTest({
  FauxDepot? depot,
  DateTime? aujourdhui,
  int maxReessais = 0,
  bool modeOptimiste = false,
  Future<void> Function(Duration)? attendre,
}) {
  final depotEffectif = depot ?? FauxDepot();
  return MultiProvider(
    providers: [
      Provider<DepotTaches>.value(value: depotEffectif),
      ChangeNotifierProvider<TachesViewModel>(
        create: (_) => TachesViewModel(
          depot: depotEffectif,
          maxReessais: maxReessais,
          modeOptimiste: modeOptimiste,
          attendre: attendre ?? (_) async {},
        )..charger(),
      ),
    ],
    child: MesTachesApp(aujourdhui: aujourdhui),
  );
}
