import 'package:mes_taches/donnees/service_taches.dart';
import 'package:mes_taches/modele/taches.dart';

/// Contrat abstrait d'accès aux tâches pour la couche de présentation.
///
/// Le ViewModel ne dépend que de cette interface : l'application réelle lui
/// injecte [DepotTachesDistant], tandis que les tests unitaires et de widgets
/// lui substituent un faux dépôt en mémoire sans serveur ni réseau.
abstract interface class DepotTaches {
  /// Récupère la liste complète des tâches.
  Future<List<Tache>> lireTaches();

  /// Crée une nouvelle tâche et renvoie la tâche confirmée avec son `id`.
  Future<Tache> creerTache({
    required String titre,
    Priorite priorite = Priorite.normale,
    Echeance echeance = const Echeance.aucune(),
    String? note,
  });

  /// Remplace intégralement une tâche existante et renvoie la tâche confirmée.
  Future<Tache> remplacerTache(Tache tache);

  /// Supprime la tâche d'identifiant [id].
  Future<void> supprimerTache(String id);
}

/// Implémentation du dépôt adossée au service REST via [ServiceTaches].
class DepotTachesDistant implements DepotTaches {
  const DepotTachesDistant(this._service);

  final ServiceTaches _service;

  @override
  Future<List<Tache>> lireTaches() => _service.lireTaches();

  @override
  Future<Tache> creerTache({
    required String titre,
    Priorite priorite = Priorite.normale,
    Echeance echeance = const Echeance.aucune(),
    String? note,
  }) => _service.creerTache(
    titre: titre,
    priorite: priorite,
    echeance: echeance,
    note: note,
  );

  @override
  Future<Tache> remplacerTache(Tache tache) => _service.remplacerTache(tache);

  @override
  Future<void> supprimerTache(String id) => _service.supprimerTache(id);
}
