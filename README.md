# <img src="icona.png" width="40" alt=""> Catalogo F-Droid di Fabio Carletti aka Ryuw

```text
        .-"""""""""-.
      .'  .-------.  '.
     /  .'         '.  \
    |  +-------------+  |
   .-. |             | .-.     A S C O L T A R I O
   | |=|    o   o    |=| |     cerca nel parlato dei video
   | |=|     \_/     |=| |
   '-' |             | '-'     catalogo F-Droid
       |  =========  |         di Fabio Carletti aka Ryuw
       |  =====      |
       +-------------+
```

Le mie app Android, con gli aggiornamenti automatici in [F-Droid](https://f-droid.org). È un catalogo personale: non fa parte di quello ufficiale.

## Aggiungerlo

Dal telefono apri **[la pagina del catalogo](https://fabiocarlettiryuw.github.io/fdroid/)** e tocca "Aggiungi a F-Droid".

Oppure, in F-Droid, vai nelle impostazioni dei repository e aggiungi:

```
https://fabiocarlettiryuw.github.io/fdroid/repo?fingerprint=19B2054419206C1E4962F758383EB7AACCB98DA7CDC76BB7978C70A48238BACF
```

L'impronta permette a F-Droid di riconoscere la firma del catalogo e di rifiutare una copia modificata.

## App

| App | A cosa serve | Codice |
|---|---|---|
| **Ascoltario** | Cerca nel parlato dei video e riparte dalla frase esatta | [ascoltario](https://github.com/fabiocarlettiryuw/ascoltario) |

Gli APK sono gli stessi delle release su GitHub, con la stessa firma. Se hai già installato Ascoltario da lì, F-Droid lo aggiorna senza reinstallarlo.

## Pubblicare una nuova versione

Prima esce la release di Ascoltario su GitHub. Poi:

```
./pubblica.sh
```

Lo script scarica l'ultima release, controlla impronta e firma dell'APK, firma l'indice e chiede conferma prima di pubblicare. La chiave del catalogo sta fuori da questo progetto.
