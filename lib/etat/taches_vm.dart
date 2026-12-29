import 'package:flutter/foundation.dart';
import 'package:mes_taches/donnees/depot_taches.dart';
import 'package:mes_taches/donnees/erreurs.dart';
import 'package:mes_taches/etat/etat_taches.dart';
import 'package:mes_taches/modele/taches.dart';

/// Source de vérité unique et partagée de l'application « Mes tâches ».
///
/// Ce ViewModel orchestre les échanges asynchrones via [DepotTaches], expose
/// l'[EtatTaches] courant, les filtres, le tri, le compteur et les opérations
/// sur les tâches, sans connaître ni HTTP ni aucun widget Flutter.
class TachesViewModel extends ChangeNotifier {
  TachesViewModel({
    required this._depot,
    this.maxReessais = 3,
    this.delaiInitialReessai = const Duration(milliseconds: 500),
    Future<void> Function(Duration)? attendre,
    this._modeOptimiste = false,
  }) : _attendre = attendre ?? Future<void>.delayed;

  final DepotTaches _depot;
  final Future<void> Function(Duration) _attendre;

  /// Nombre maximal de réessais automatiques lors d'une lecture (`GET`) en
  /// échec de transport ou de panne 5xx (bonus E1).
  final int maxReessais;

  /// Délai avant le premier réessai automatique ; doublé à chaque essai suivant.
  final Duration delaiInitialReessai;

  EtatTaches _etat = const EtatChargement();
  FiltreTaches _filtreActif = FiltreTaches.toutes;
  TriTaches _triActif = TriTaches.defaut;
  String? _idTacheSelectionnee;
  bool _modeOptimiste;
  bool _creationEnCours = false;
  final Set<String> _operationsEnCours = <String>{};
  int _jetonChargement = 0;

  /// État courant de la liste (chargement, vide, données ou erreur).
  EtatTaches get etat => _etat;

  /// Filtre actuellement sélectionné.
  FiltreTaches get filtreActif => _filtreActif;

  /// Critère de tri actuellement sélectionné.
  TriTaches get triActif => _triActif;

  /// Identifiant de la tâche sélectionnée (mode grand écran Master-Detail).
  String? get idTacheSelectionnee => _idTacheSelectionnee;

  /// Indique si la coche utilise la mise à jour optimiste avec retour arrière (bonus E2)
  /// plutôt que la mise à jour après confirmation serveur (C2, mode par défaut).
  bool get modeOptimiste => _modeOptimiste;

  /// Vrai lorsqu'une création (`POST`) est en attente de réponse du service.
  bool get creationEnCours => _creationEnCours;

  /// Vrai lorsqu'une écriture (`PUT` ou `DELETE`) est en cours sur la tâche [id].
  bool operationEnCours(String id) => _operationsEnCours.contains(id);

  /// Liste complète des tâches chargées (vide hors de l'état [EtatDonnees]).
  List<Tache> get taches => switch (_etat) {
    EtatDonnees(:final taches) => taches,
    _ => const <Tache>[],
  };

  /// Liste des tâches filtrée selon [filtreActif].
  List<Tache> get tachesFiltrees => switch (_filtreActif) {
    FiltreTaches.toutes => taches,
    FiltreTaches.aFaire => taches.where((t) => !t.faite).toList(),
    FiltreTaches.faites => taches.where((t) => t.faite).toList(),
  };

  /// Bilan global (`faites`, `total`) calculé sur l'ensemble des tâches.
  ({int faites, int total}) get bilanTaches => bilan(taches);

  /// Nombre global de tâches restant à faire.
  int get nombreAFaire {
    final b = bilanTaches;
    return b.total - b.faites;
  }

  /// Recherche une tâche par son [id] dans la source de vérité partagée.
  Tache? tacheParId(String id) {
    for (final t in taches) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Tâche actuellement sélectionnée pour le panneau Master-Detail.
  Tache? get tacheSelectionnee =>
      _idTacheSelectionnee == null ? null : tacheParId(_idTacheSelectionnee!);

  /// Modifie le filtre actif.
  void changerFiltre(FiltreTaches filtre) {
    if (_filtreActif == filtre) return;
    _filtreActif = filtre;
    notifyListeners();
  }

  /// Modifie le critère de tri actif.
  void changerTri(TriTaches tri) {
    if (_triActif == tri) return;
    _triActif = tri;
    notifyListeners();
  }

  /// Sélectionne une tâche dans la vue adaptative grand écran.
  void selectionnerTache(String? id) {
    if (_idTacheSelectionnee == id) return;
    _idTacheSelectionnee = id;
    notifyListeners();
  }

  /// Active ou désactive la mise à jour optimiste de la coche (bonus E2).
  void changerModeOptimiste(bool actif) {
    if (_modeOptimiste == actif) return;
    _modeOptimiste = actif;
    notifyListeners();
  }

  /// Charge ou rafraîchit la liste des tâches depuis le dépôt.
  ///
  /// En cas d'échec transitoire ([ErreurTransport] ou [ErreurPanneServeur]),
  /// réessaie automatiquement au plus [maxReessais] fois avec un délai qui
  /// double entre chaque essai (bonus E1), tout en informant l'interface via
  /// [EtatChargement]. Les refus 4xx et réponses illisibles ne sont pas réessayés.
  Future<void> charger() async {
    final jeton = ++_jetonChargement;
    final totalEssais = maxReessais + 1;
    _etat = EtatChargement(tentative: 1, maxTentatives: totalEssais);
    notifyListeners();

    var essai = 0;
    while (true) {
      try {
        final resultat = await _depot.lireTaches();
        if (jeton != _jetonChargement) return;
        _etat = resultat.isEmpty ? const EtatVide() : EtatDonnees(resultat);
        if (_idTacheSelectionnee != null &&
            tacheParId(_idTacheSelectionnee!) == null) {
          _idTacheSelectionnee = null;
        }
        notifyListeners();
        return;
      } on ErreurTaches catch (e) {
        if (jeton != _jetonChargement) return;
        final estTransitoire = e is ErreurTransport || e is ErreurPanneServeur;
        if (estTransitoire && essai < maxReessais) {
          final delai = delaiInitialReessai * (1 << essai);
          essai++;
          _etat = EtatChargement(
            tentative: essai + 1,
            maxTentatives: totalEssais,
          );
          notifyListeners();
          await _attendre(delai);
          if (jeton != _jetonChargement) return;
          continue;
        }
        _etat = EtatErreur(messagePourErreur(e));
        notifyListeners();
        return;
      }
    }
  }

  /// Crée une nouvelle tâche via le dépôt (`POST`).
  ///
  /// Ajoute la tâche confirmée (avec l'identifiant attribué par le service)
  /// et renvoie `null` en cas de succès, ou le message d'erreur en cas d'échec.
  Future<String?> creerTache({
    required String titre,
    Priorite priorite = Priorite.normale,
    Echeance echeance = const Echeance.aucune(),
    String? note,
  }) async {
    if (_creationEnCours) return null;
    _creationEnCours = true;
    notifyListeners();

    try {
      final creee = await _depot.creerTache(
        titre: titre,
        priorite: priorite,
        echeance: echeance,
        note: note,
      );
      switch (_etat) {
        case EtatDonnees(:final taches):
          _etat = EtatDonnees([...taches, creee]);
        case EtatVide():
          _etat = EtatDonnees([creee]);
        case EtatChargement() || EtatErreur():
          break;
      }
      _idTacheSelectionnee = creee.id;
      return null;
    } on ErreurTaches catch (e) {
      return messagePourErreur(e);
    } finally {
      _creationEnCours = false;
      notifyListeners();
    }
  }

  /// Coche ou décoche la tâche [id] (`PUT`).
  ///
  /// - Par défaut ([modeOptimiste] = `false`, étape C2) : l'état ne change
  ///   qu'après confirmation du service, et reste intact en cas d'échec.
  /// - En mode optimiste ([modeOptimiste] = `true`, bonus E2) : la coche est
  ///   appliquée immédiatement, puis confirmée ou restaurée en cas d'échec.
  Future<String?> basculerTache(String id) async {
    if (_operationsEnCours.contains(id)) return null;
    final avant = tacheParId(id);
    if (avant == null) return 'Tâche introuvable.';

    final souhaitee = avant.copierAvec(faite: !avant.faite);
    final optimiste = _modeOptimiste;
    _operationsEnCours.add(id);
    if (optimiste) {
      _remplacerDansEtat(souhaitee);
    }
    notifyListeners();

    try {
      final confirmee = await _depot.remplacerTache(souhaitee);
      _remplacerDansEtat(confirmee);
      return null;
    } on ErreurTaches catch (e) {
      if (optimiste) {
        _remplacerDansEtat(avant);
        return 'Mise à jour annulée (état restauré) : ${messagePourErreur(e)}';
      }
      return messagePourErreur(e);
    } finally {
      _operationsEnCours.remove(id);
      notifyListeners();
    }
  }

  /// Remplace une tâche modifiée depuis le formulaire (`PUT`, bonus E3).
  ///
  /// L'interface n'est mise à jour qu'après confirmation `200` du service.
  Future<String?> modifierTache(Tache tacheModifiee) async {
    final id = tacheModifiee.id;
    if (_operationsEnCours.contains(id)) return null;
    _operationsEnCours.add(id);
    notifyListeners();

    try {
      final confirmee = await _depot.remplacerTache(tacheModifiee);
      _remplacerDansEtat(confirmee);
      return null;
    } on ErreurTaches catch (e) {
      return messagePourErreur(e);
    } finally {
      _operationsEnCours.remove(id);
      notifyListeners();
    }
  }

  /// Supprime la tâche [id] (`DELETE`, étape C3).
  ///
  /// La tâche n'est retirée de l'état qu'après confirmation `204` du service.
  Future<String?> supprimerTache(String id) async {
    if (_operationsEnCours.contains(id)) return null;
    _operationsEnCours.add(id);
    notifyListeners();

    try {
      await _depot.supprimerTache(id);
      if (_etat case EtatDonnees(:final taches)) {
        final restantes = [
          for (final t in taches)
            if (t.id != id) t,
        ];
        _etat = restantes.isEmpty ? const EtatVide() : EtatDonnees(restantes);
      }
      if (_idTacheSelectionnee == id) {
        _idTacheSelectionnee = null;
      }
      return null;
    } on ErreurTaches catch (e) {
      return messagePourErreur(e);
    } finally {
      _operationsEnCours.remove(id);
      notifyListeners();
    }
  }

  void _remplacerDansEtat(Tache remplacee) {
    if (_etat case EtatDonnees(:final taches)) {
      _etat = EtatDonnees([
        for (final t in taches) t.id == remplacee.id ? remplacee : t,
      ]);
    }
  }
}
