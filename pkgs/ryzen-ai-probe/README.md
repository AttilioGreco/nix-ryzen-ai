# Diagnostica Ryzen AI per Linux x86-64

Il pacchetto opzionale usa XRT compilato dai sorgenti e ONNX Runtime di AMD 1.9.0. Il driver
`amdxdna` e il firmware sono quelli dell'host. Il pacchetto AMD occupa circa
2,4 GB e la build richiede diversi GB temporanei. Non installa driver o servizi.

## Licenze e provenienza

Prima di scaricare o usare i file, leggere le [condizioni AMD e di terzi](https://ryzenai.docs.amd.com/en/latest/licenses.html).
Solo se si accettano i termini applicabili, procurarsi il pacchetto
Ryzen AI Runtime 1.9.0 dalla [pagina ufficiale Linux](https://ryzenai.docs.amd.com/en/latest/linux.html).
Nella directory dei download importarlo nello store locale.

```bash
nix-store --add-fixed sha256 ryzen-ai-runtime_1.9.0-1_amd64.deb
```

Tenere il pacchetto, i risultati della build e le relative dipendenze fuori
da release, immagini, build remote e cache pubbliche. Disattivare eventuali
hook di pubblicazione automatica della cache. La variabile nel comando indica
la scelta locale per questa build. Non viene impostata dal flake.

## Prova locale

Con una NPU compatibile e accessibile, eseguire il test AMD e poi il modello
E5 Small di Mail Cat. Il secondo comando usa una sequenza sintetica di 256
token con batch 1. Nessuno dei due legge messaggi o scrive nell'indice.

```bash
RYZEN_AI_ACCEPT_LICENSES=1 nix run --impure .#ryzen-ai-probe
RYZEN_AI_ACCEPT_LICENSES=1 nix run --impure .#ryzen-ai-probe -- ~/.local/share/mail-cat/models/761b726dd34fb83930e26aab4e9ac3899aa1fa78/onnx/model_quantized.onnx
```

Se il limite di memoria bloccabile è insufficiente (`ulimit -Hl`), avviare
il test come utente normale in una unità transitoria del gestore di sistema.
Il limite di 1 GiB vale per la singola unità. Con `sudo` si crea soltanto
l'unità. Compilare il pacchetto come utente e passare il percorso assoluto.

```bash
probe=$(RYZEN_AI_ACCEPT_LICENSES=1 nix build --impure --no-link --print-out-paths .#ryzen-ai-probe)
sudo systemd-run --collect --wait --pipe --uid="$(id -u)" -p LimitMEMLOCK=1G \
  "$probe/bin/ryzen-ai-probe"
```

Per E5 aggiungere alla fine il percorso assoluto del modello. Usare solo
file ONNX attendibili. Il test esegue il codice del runtime del fornitore.

## Interpretazione

Il test confronta il primo tensore in uscita con ONNX Runtime CPU e riporta
il coseno per tre esecuzioni. Fallisce se il coseno è inferiore a 0,99,
se il profilo non riporta Vitis AI o se l'inferenza fallisce. La soglia è
un controllo preliminare. Per l'uso in produzione servono verifiche su testi,
pooling e classificazione reali. I conteggi per provider sono eventi del
profilo, non percentuali di utilizzo hardware. Anche operatori assegnati a
Vitis AI possono usare la CPU. Verificare le partizioni e i tempi prima di
abilitare un backend. Il pacchetto non cambia il backend del server Mail Cat.

## Integrazione proposta per Mail Cat

Questo test è una diagnostica separata. Il server distribuito continua a
usare il suo motore CPU. Per un client destinato a macchine diverse:

1. Distribuire il client con il backend CPU. Lasciare gli embedding facoltativi.
   Installare il backend hardware solo su richiesta, fuori dal processo che
   accede agli account. Nessuna dipendenza da AMD nel pacchetto base.
2. Avviare un processo di inferenza locale per utente, con accesso al dispositivo,
   al modello verificato e a una cache privata. Limitare la memoria bloccabile
   nel servizio di sistema che lo avvia. Su NixOS un servizio utente da solo
   non può superare il limite rigido ereditato. Passare solo i tensori necessari
   su un socket privato. Evitare accesso alla rete, al database e ai token OAuth.
3. In modalità automatica confrontare latenza, throughput a caldo e qualità
   degli embedding con la CPU. Verificare su testi sintetici multilingue la
   tokenizzazione, la maschera, il pooling e la stabilità dei vicini. Mostrare
   backend richiesto, backend effettivo e motivo di un eventuale ripiego.
4. Riutilizzare la compilazione solo con la stessa revisione del modello, forma
   degli input, runtime, firmware e dispositivo. Per un indice incompatibile,
   ricostruire in parallelo e promuovere il nuovo indice dopo la validazione.
   Evitare di invalidare la posta indicizzata al solo cambio di hardware.
