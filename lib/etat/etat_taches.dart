import 'package:mes_taches/modele/taches.dart';

/// Filtres disponibles pour la liste des tâches.
enum FiltreTaches {
  toutes('Toutes'),
  aFaire('À faire'),
  faites('Faites');

  const FiltreTaches(this.libelle);

  final String libelle;
}

/// Critères de tri disponibles pour l'affichage.
enum TriTaches {
  defaut('Ordre par défaut'),
  priorite('Priorité'),
  echeance('Échéance'),
  titre('Titre');

  const TriTaches(this.libelle);

  final String libelle;
}

/// Représentation explicite et mutuellement exclusive des quatre états
/// possibles de l'écran de liste.
///
/// La classe étant scellée (`sealed`), un état incohérent (« chargement et
/// erreur » ou « vide avec des tâches ») ne peut pas être représenté et le
/// compilateur impose un traitement exhaustif dans la vue.
sealed class EtatTaches {
  const EtatTaches();
}

/// Chargement de la liste en cours (initial ou réessai automatique E1).
final class EtatChargement extends EtatTaches {
  const EtatChargement({this.tentative = 1, this.maxTentatives = 1});

  /// Numéro de l'essai courant (1 = premier essai, 2..maxTentatives = réessais).
  final int tentative;

  /// Nombre maximal d'essais prévus (1 + nombre maximal de réessais).
  final int maxTentatives;

  /// Vrai lorsqu'un réessai automatique est en cours après un premier échec.
  bool get estReessai => tentative > 1;

  /// Numéro du réessai courant (`1..totalReessais`).
  int get numeroReessai => tentative - 1;

  /// Nombre maximal de réessais automatiques configurés.
  int get totalReessais => maxTentatives - 1;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EtatChargement &&
          tentative == other.tentative &&
          maxTentatives == other.maxTentatives;

  @override
  int get hashCode => Object.hash(tentative, maxTentatives);
}

/// Le service a répondu avec succès mais ne contient aucune tâche.
final class EtatVide extends EtatTaches {
  const EtatVide();

  @override
  bool operator ==(Object other) => identical(this, other) || other is EtatVide;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// Le service a fourni une liste non vide de tâches immuables.
final class EtatDonnees extends EtatTaches {
  EtatDonnees(List<Tache> taches)
    : assert(taches.isNotEmpty, 'Utiliser EtatVide pour une liste vide.'),
      taches = List<Tache>.unmodifiable(taches);

  /// Liste immuable des tâches confirmées.
  final List<Tache> taches;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! EtatDonnees || taches.length != other.taches.length) {
      return false;
    }
    for (var i = 0; i < taches.length; i++) {
      if (taches[i] != other.taches[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(taches);
}

/// La lecture des tâches a échoué avec un [message] lisible pour l'utilisateur.
final class EtatErreur extends EtatTaches {
  const EtatErreur(this.message);

  /// Message explicatif issu de la famille d'échec correspondante.
  final String message;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is EtatErreur && message == other.message;

  @override
  int get hashCode => message.hashCode;
}
