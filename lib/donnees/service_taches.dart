import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:mes_taches/donnees/erreurs.dart';
import 'package:mes_taches/modele/taches.dart';

/// Client HTTP sans état parlant au service REST des tâches.
///
/// Reçoit son [http.Client] et l'adresse [base] par injection afin de permettre
/// les tests unitaires hors réseau avec `MockClient`.
///
/// Le délai d'attente par défaut ([delai] = 5 secondes) est choisi pour :
/// - tolérer une latence réseau réaliste, l'option `--latence 1500` (1,5 s)
///   ainsi que le scénario `lent` du serveur (3 s) ;
/// - interrompre rapidement une requête bloquée (scénario `bloque` de 30 s ou
///   perte silencieuse de paquets) sans figer l'interface.
class ServiceTaches {
  ServiceTaches({
    required this._client,
    required Uri base,
    this.delai = const Duration(seconds: 5),
  }) : _base = _normaliserBase(base);

  final http.Client _client;
  final Uri _base;

  /// Délai maximal accordé à chaque requête HTTP.
  final Duration delai;

  static Uri _normaliserBase(Uri base) =>
      base.path.endsWith('/') ? base : base.replace(path: '${base.path}/');

  /// Lit l'ensemble des tâches (`GET /taches`, statut attendu : `200`).
  Future<List<Tache>> lireTaches() async {
    final reponse = await _executer(
      () => _client.get(_base.resolve('taches')),
      statutAttendu: 200,
    );
    final json = _decoderJson(reponse);
    if (json is! List<Object?>) {
      throw const ErreurReponseIllisible(
        'Une liste JSON de tâches était attendue.',
      );
    }
    return [for (final element in json) _tacheDepuisObjet(element)];
  }

  /// Lit une tâche par son identifiant (`GET /taches/{id}`, statut attendu : `200`).
  Future<Tache> lireTache(String id) async {
    final chemin = 'taches/${Uri.encodeComponent(id)}';
    final reponse = await _executer(
      () => _client.get(_base.resolve(chemin)),
      statutAttendu: 200,
    );
    return _tacheDepuisObjet(_decoderJson(reponse));
  }

  /// Crée une nouvelle tâche (`POST /taches`, statut attendu : `201`).
  ///
  /// Conformément au contrat du service, le corps envoyé ne comporte pas de
  /// clé `id` : l'identifiant est attribué par le service dans la réponse `201`.
  Future<Tache> creerTache({
    required String titre,
    Priorite priorite = Priorite.normale,
    Echeance echeance = const Echeance.aucune(),
    String? note,
  }) async {
    final noteNormalisee = (note != null && note.trim().isEmpty) ? null : note;
    final brouillon = Tache(
      id: '_nouvelle_',
      titre: titre,
      priorite: priorite,
      echeance: echeance,
      note: noteNormalisee,
      faite: false,
    );
    final corpsJson = tacheVersJson(brouillon)..remove('id');

    final reponse = await _executer(
      () => _client.post(
        _base.resolve('taches'),
        headers: const {'content-type': 'application/json; charset=utf-8'},
        body: jsonEncode(corpsJson),
      ),
      statutAttendu: 201,
    );
    return _tacheDepuisObjet(_decoderJson(reponse));
  }

  /// Remplace intégralement une tâche existante (`PUT /taches/{id}`, statut attendu : `200`).
  Future<Tache> remplacerTache(Tache tache) async {
    final tacheNormalisee = (tache.note != null && tache.note!.trim().isEmpty)
        ? tache.copierAvec(note: null)
        : tache;
    final corpsJson = tacheVersJson(tacheNormalisee);
    final chemin = 'taches/${Uri.encodeComponent(tache.id)}';

    final reponse = await _executer(
      () => _client.put(
        _base.resolve(chemin),
        headers: const {'content-type': 'application/json; charset=utf-8'},
        body: jsonEncode(corpsJson),
      ),
      statutAttendu: 200,
    );
    return _tacheDepuisObjet(_decoderJson(reponse));
  }

  /// Supprime une tâche (`DELETE /taches/{id}`, statut attendu : `204`).
  Future<void> supprimerTache(String id) async {
    final chemin = 'taches/${Uri.encodeComponent(id)}';
    await _executer(
      () => _client.delete(_base.resolve(chemin)),
      statutAttendu: 204,
    );
  }

  Future<http.Response> _executer(
    Future<http.Response> Function() envoyer, {
    required int statutAttendu,
  }) async {
    final http.Response reponse;
    try {
      reponse = await envoyer().timeout(delai);
    } on TimeoutException {
      throw const ErreurTransport(
        'Aucune réponse reçue dans le délai imparti.',
        delaiDepasse: true,
      );
    } on http.ClientException catch (e) {
      throw ErreurTransport(e.message);
    } on ErreurTaches {
      rethrow;
    } on Object catch (e) {
      throw ErreurTransport('$e');
    }

    final code = reponse.statusCode;
    if (code >= 400 && code < 500) {
      throw ErreurRefus(code, _extraireMessageErreur(reponse));
    }
    if (code >= 500 && code < 600) {
      throw ErreurPanneServeur(code, _extraireMessageErreur(reponse));
    }
    if (code != statutAttendu) {
      throw ErreurReponseIllisible(
        'Statut HTTP inattendu : $code ($statutAttendu attendu).',
      );
    }
    return reponse;
  }

  Object? _decoderJson(http.Response reponse) {
    try {
      final texte = utf8.decode(reponse.bodyBytes);
      return jsonDecode(texte);
    } on FormatException catch (e) {
      throw ErreurReponseIllisible(
        'Corps UTF-8 ou JSON illisible : ${e.message}',
      );
    }
  }

  Tache _tacheDepuisObjet(Object? objet) {
    if (objet is! Map<String, Object?>) {
      throw const ErreurReponseIllisible(
        'Un objet JSON de tâche était attendu.',
      );
    }
    try {
      return tacheDepuisJson(objet);
    } on FormatException catch (e) {
      throw ErreurReponseIllisible('Tâche hors contrat : ${e.message}');
    } on TypeError catch (e) {
      throw ErreurReponseIllisible('Type JSON inattendu : $e');
    }
  }

  String _extraireMessageErreur(http.Response reponse) {
    try {
      final decode = jsonDecode(utf8.decode(reponse.bodyBytes));
      if (decode case {'erreur': final String message}
          when message.isNotEmpty) {
        return message;
      }
    } on FormatException {
      // Corps absent ou non JSON : repli sur le code HTTP.
    }
    return 'HTTP ${reponse.statusCode}';
  }
}
