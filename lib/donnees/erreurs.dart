/// Hiérarchie scellée des échecs possibles lors des échanges avec le service REST.
///
/// Toute erreur levée par la couche d'accès aux données est une sous-classe de
/// [ErreurTaches] : aucune exception technique brute (`ClientException`,
/// `TimeoutException`, `SocketException`, `FormatException`, `TypeError`)
/// ne remonte vers le reste de l'application.
library;

/// Classe de base scellée représentant un échec applicatif typé.
sealed class ErreurTaches implements Exception {
  const ErreurTaches(this.detail);

  /// Détail technique ou message renvoyé par le service distant.
  final String detail;

  @override
  String toString() => messagePourErreur(this);
}

/// 1. Échec de transport : aucune réponse HTTP reçue (serveur arrêté,
/// connexion refusée, réseau indisponible ou délai d'attente dépassé).
final class ErreurTransport extends ErreurTaches {
  const ErreurTransport(super.detail, {this.delaiDepasse = false});

  /// Indique si l'échec résulte d'un dépassement du délai d'attente client.
  final bool delaiDepasse;
}

/// 2. Refus explicite du service (statuts 4xx : 400 validation refusée,
/// 404 tâche ou ressource introuvable, etc.), porteur du message `erreur`
/// renvoyé par le serveur.
final class ErreurRefus extends ErreurTaches {
  const ErreurRefus(this.statut, super.detail);

  /// Code de statut HTTP reçu (ex. `400`, `404`).
  final int statut;
}

/// 3. Panne du service distant (statuts 5xx : `500`, `503`, etc.).
final class ErreurPanneServeur extends ErreurTaches {
  const ErreurPanneServeur(this.statut, super.detail);

  /// Code de statut HTTP reçu (ex. `500`).
  final int statut;
}

/// 4. Réponse reçue mais illisible ou hors contrat (UTF-8 invalide, JSON
/// tronqué, structure inattendue, statut de succès non conforme ou champs
/// métier invalides).
final class ErreurReponseIllisible extends ErreurTaches {
  const ErreurReponseIllisible(super.detail);
}

/// Produit le message lisible destiné à l'utilisateur final pour chaque
/// famille d'échec. Ce point unique garantit l'homogénéité des messages
/// affichés dans toute l'application.
String messagePourErreur(ErreurTaches erreur) => switch (erreur) {
  ErreurTransport(delaiDepasse: true) =>
    'Délai d’attente dépassé : le service met trop de temps à répondre.',
  ErreurTransport(delaiDepasse: false) =>
    'Service injoignable : vérifiez que le serveur est démarré.',
  ErreurRefus(statut: 404, :final detail) => 'Ressource introuvable : $detail',
  ErreurRefus(:final detail) => 'Opération refusée : $detail',
  ErreurPanneServeur(:final statut, :final detail) =>
    detail.isNotEmpty && detail != 'HTTP $statut'
        ? 'Panne du service ($statut) : $detail'
        : 'Panne du service ($statut). Veuillez réessayer.',
  ErreurReponseIllisible() =>
    'Réponse du service illisible ou non conforme au contrat.',
};
