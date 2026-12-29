import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mes_taches/donnees/erreurs.dart';
import 'package:mes_taches/donnees/service_taches.dart';
import 'package:mes_taches/modele/taches.dart';

/// Construit un [ServiceTaches] branché sur un [MockClient] sans réseau.
ServiceTaches creerServiceSimule(
  MockClientHandler handler, {
  String base = 'http://localhost:8080/',
  Duration delai = const Duration(milliseconds: 200),
}) {
  return ServiceTaches(
    client: MockClient(handler),
    base: Uri.parse(base),
    delai: delai,
  );
}

/// Construit une réponse HTTP encodée en UTF-8.
http.Response reponseJson(
  Object? corps, {
  int statut = 200,
  String contentType = 'application/json',
}) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(corps)),
    statut,
    headers: {'content-type': contentType},
  );
}

void main() {
  group('D1 · ServiceTaches — Lecture (GET)', () {
    test('GET /taches (200) renvoie la liste de Tache typées avec décodage UTF-8 correct', () async {
      final service = creerServiceSimule((requete) async {
        expect(requete.method, 'GET');
        expect(requete.url.toString(), 'http://localhost:8080/taches');
        // Sans charset explicite dans content-type : vérifie l'usage de utf8.decode(bodyBytes)
        return reponseJson([
          {
            'id': 't1',
            'title': 'Installer Flutter',
            'priority': 'high',
            'done': true,
          },
          {
            'id': 't2',
            'title': 'Réviser les classes scellées & états',
            'priority': 'normal',
            'done': false,
            'due': '2026-12-15',
            'note': 'éàèùç — accents préservés',
          },
        ]);
      });

      final taches = await service.lireTaches();
      expect(taches, hasLength(2));
      expect(
        taches[0],
        equals(
          Tache(
            id: 't1',
            titre: 'Installer Flutter',
            priorite: Priorite.haute,
            faite: true,
          ),
        ),
      );
      expect(
        taches[1],
        equals(
          Tache(
            id: 't2',
            titre: 'Réviser les classes scellées & états',
            priorite: Priorite.normale,
            echeance: Echeance.date(DateTime(2026, 12, 15)),
            note: 'éàèùç — accents préservés',
            faite: false,
          ),
        ),
      );
    });

    test(
      'GET /taches (200) avec tableau vide renvoie une liste vide sans erreur',
      () async {
        final service = creerServiceSimule((_) async => reponseJson(const []));
        expect(await service.lireTaches(), isEmpty);
      },
    );

    test(
      'GET /taches/{id} (200) renvoie la tâche typée correspondante',
      () async {
        final service = creerServiceSimule((requete) async {
          expect(requete.method, 'GET');
          expect(requete.url.path, '/taches/t5');
          return reponseJson({
            'id': 't5',
            'title': 'Renouveler le passeport',
            'priority': 'high',
            'done': false,
            'due': '2027-01-15',
          });
        });

        final tache = await service.lireTache('t5');
        expect(tache.id, 't5');
        expect(tache.titre, 'Renouveler le passeport');
        expect(tache.priorite, Priorite.haute);
        expect(tache.echeance, Echeance.date(DateTime(2027, 1, 15)));
      },
    );
  });

  group('D1 · ServiceTaches — Quatre familles d’échecs typés', () {
    test(
      'refus 404 lève ErreurRefus avec le statut 404 et le message du service',
      () async {
        final service = creerServiceSimule(
          (_) async =>
              reponseJson({'erreur': 'tâche introuvable : t99'}, statut: 404),
        );

        await expectLater(
          service.lireTache('t99'),
          throwsA(
            isA<ErreurRefus>()
                .having((e) => e.statut, 'statut', 404)
                .having((e) => e.detail, 'detail', 'tâche introuvable : t99'),
          ),
        );
      },
    );

    test('refus 400 lève ErreurRefus avec le statut 400 et le message de validation du service', () async {
      final service = creerServiceSimule(
        (_) async => reponseJson({
          'erreur': '« title » : ne doit pas être vide',
        }, statut: 400),
      );

      await expectLater(
        service.creerTache(titre: 'Valide côté client'),
        throwsA(
          isA<ErreurRefus>()
              .having((e) => e.statut, 'statut', 400)
              .having(
                (e) => e.detail,
                'detail',
                '« title » : ne doit pas être vide',
              ),
        ),
      );
    });

    test('panne 500 lève ErreurPanneServeur avec le statut 500 et le message du service', () async {
      final service = creerServiceSimule(
        (_) async =>
            reponseJson({'erreur': 'panne simulée du serveur'}, statut: 500),
      );

      await expectLater(
        service.lireTaches(),
        throwsA(
          isA<ErreurPanneServeur>()
              .having((e) => e.statut, 'statut', 500)
              .having((e) => e.detail, 'detail', 'panne simulée du serveur'),
        ),
      );
    });

    test('réponse illisible (JSON tronqué ou UTF-8 invalide) lève ErreurReponseIllisible', () async {
      final serviceJsonTronque = creerServiceSimule(
        (_) async => http.Response('[{"id": "t1", "title": "Installer', 200),
      );
      await expectLater(
        serviceJsonTronque.lireTaches(),
        throwsA(isA<ErreurReponseIllisible>()),
      );

      final serviceUtf8Invalide = creerServiceSimule(
        (_) async => http.Response.bytes([0xFF, 0xFE, 0xFA], 200),
      );
      await expectLater(
        serviceUtf8Invalide.lireTaches(),
        throwsA(isA<ErreurReponseIllisible>()),
      );
    });

    test('réponse hors contrat (objet au lieu de liste, priorité inconnue, clé absente ou statut inattendu) lève ErreurReponseIllisible', () async {
      // Objet JSON au lieu d'une liste sur GET /taches
      final serviceObjet = creerServiceSimule(
        (_) async => reponseJson({'taches': const []}),
      );
      await expectLater(
        serviceObjet.lireTaches(),
        throwsA(isA<ErreurReponseIllisible>()),
      );

      // Priorité hors contrat (scénario « inattendu » du serveur)
      final servicePrioriteInconnue = creerServiceSimule(
        (_) async => reponseJson([
          {
            'id': 't1',
            'title': 'Installer Flutter',
            'priority': 'urgent',
            'done': true,
          },
        ]),
      );
      await expectLater(
        servicePrioriteInconnue.lireTaches(),
        throwsA(isA<ErreurReponseIllisible>()),
      );

      // Statut 200 au lieu de 204 sur DELETE (scénario « inattendu » pendant DELETE)
      final serviceStatutInattendu = creerServiceSimule(
        (_) async => reponseJson({'id': 't1'}, statut: 200),
      );
      await expectLater(
        serviceStatutInattendu.supprimerTache('t1'),
        throwsA(isA<ErreurReponseIllisible>()),
      );
    });

    test('échec de transport (ClientException) lève ErreurTransport sans delaiDepasse', () async {
      final service = creerServiceSimule(
        (req) async => throw http.ClientException('Connexion refusée', req.url),
      );

      await expectLater(
        service.lireTaches(),
        throwsA(
          isA<ErreurTransport>().having(
            (e) => e.delaiDepasse,
            'delaiDepasse',
            isFalse,
          ),
        ),
      );
    });

    test(
      'délai d’attente dépassé lève ErreurTransport avec delaiDepasse à true',
      () async {
        final service = creerServiceSimule((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 500));
          return reponseJson(const []);
        }, delai: const Duration(milliseconds: 50));

        await expectLater(
          service.lireTaches(),
          throwsA(
            isA<ErreurTransport>().having(
              (e) => e.delaiDepasse,
              'delaiDepasse',
              isTrue,
            ),
          ),
        );
      },
    );

    test('messagePourErreur fournit un message utilisateur lisible pour chaque famille', () {
      expect(
        messagePourErreur(const ErreurTransport('x')),
        contains('injoignable'),
      );
      expect(
        messagePourErreur(const ErreurTransport('x', delaiDepasse: true)),
        contains('Délai'),
      );
      expect(
        messagePourErreur(const ErreurRefus(404, 'tâche introuvable : t9')),
        allOf(contains('introuvable'), contains('t9')),
      );
      expect(
        messagePourErreur(const ErreurRefus(400, 'titre vide')),
        allOf(contains('refusée'), contains('titre vide')),
      );
      expect(
        messagePourErreur(const ErreurPanneServeur(500, 'panne simulée')),
        allOf(contains('500'), contains('panne simulée')),
      );
      expect(
        messagePourErreur(const ErreurReponseIllisible('json cassé')),
        contains('illisible'),
      );
    });
  });

  group('D1 · ServiceTaches — Écritures (POST, PUT, DELETE)', () {
    test('POST /taches envoie la méthode, l’URL et le corps JSON sans clé id, et renvoie la tâche créée (201)', () async {
      final service = creerServiceSimule(base: 'http://localhost:8080', (
        requete,
      ) async {
        expect(requete.method, 'POST');
        expect(requete.url.toString(), 'http://localhost:8080/taches');
        expect(requete.headers['content-type'], startsWith('application/json'));

        final corpsEnvoye =
            jsonDecode(utf8.decode(requete.bodyBytes)) as Map<String, Object?>;
        expect(corpsEnvoye.containsKey('id'), isFalse);
        expect(corpsEnvoye, {
          'title': 'Préparer la démo REST',
          'priority': 'high',
          'done': false,
          'due': '2027-01-10',
          'note': 'Vérifier les scénarios du serveur',
        });

        return reponseJson({'id': 't7', ...corpsEnvoye}, statut: 201);
      });

      final creee = await service.creerTache(
        titre: 'Préparer la démo REST',
        priorite: Priorite.haute,
        echeance: Echeance.date(DateTime(2027, 1, 10)),
        note: 'Vérifier les scénarios du serveur',
      );

      expect(creee.id, 't7');
      expect(creee.titre, 'Préparer la démo REST');
      expect(creee.priorite, Priorite.haute);
      expect(creee.faite, isFalse);
      expect(creee.echeance, Echeance.date(DateTime(2027, 1, 10)));
      expect(creee.note, 'Vérifier les scénarios du serveur');
    });

    test('PUT /taches/{id} envoie toute la tâche remplacée et renvoie la tâche confirmée (200)', () async {
      final modifiee = Tache(
        id: 't2',
        titre: 'Relire le CM 02',
        priorite: Priorite.haute,
        faite: true,
      );

      final service = creerServiceSimule((requete) async {
        expect(requete.method, 'PUT');
        expect(requete.url.path, '/taches/t2');
        final corps =
            jsonDecode(utf8.decode(requete.bodyBytes)) as Map<String, Object?>;
        expect(corps, {
          'id': 't2',
          'title': 'Relire le CM 02',
          'priority': 'high',
          'done': true,
        });
        return reponseJson(corps, statut: 200);
      });

      final confirmee = await service.remplacerTache(modifiee);
      expect(confirmee, equals(modifiee));
    });

    test('DELETE /taches/{id} aboutit sur un statut 204 sans corps et lève ErreurRefus sur 404', () async {
      var supprimee = false;
      final service = creerServiceSimule((requete) async {
        expect(requete.method, 'DELETE');
        if (requete.url.path == '/taches/t3' && !supprimee) {
          supprimee = true;
          return http.Response('', 204);
        }
        return reponseJson({'erreur': 'tâche introuvable : t3'}, statut: 404);
      });

      await service.supprimerTache('t3');
      expect(supprimee, isTrue);

      await expectLater(
        service.supprimerTache('t3'),
        throwsA(isA<ErreurRefus>().having((e) => e.statut, 'statut', 404)),
      );
    });
  });
}
