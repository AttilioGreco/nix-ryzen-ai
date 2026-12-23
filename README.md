# nix-ryzen-ai

Modulo NixOS e pacchetti per le NPU AMD XDNA su Linux x86-64.
Il flake compila XRT e il plugin utente XDNA dai sorgenti. Il kernel e
il firmware restano quelli della distribuzione. Il pacchetto base non
richiede il runtime proprietario Ryzen AI, un container o Mail Cat.

## Prova senza attivazione

Dalla radice del repository:

```bash
nix flake check
nix build .#xrt-combined
./result/bin/xrt-smi examine
```

La build iniziale scarica i submodule e compila codice C++. Per contenere
il carico, si può aggiungere `--cores 4`. Il controllo del modulo e del
layout delle librerie funziona anche senza NPU. Per interrogare la macchina
servono hardware compatibile, driver `amdxdna`, firmware e permessi sul
dispositivo in `/dev/accel`. Se XRT fallisce con `mmap ... err=-11`,
controllare `ulimit -Hl`. Per una verifica isolata da NixOS:

```bash
xrt=$(nix build --no-link --print-out-paths .#xrt-combined)
sudo systemd-run --collect --wait --pipe --uid="$(id -u)" -p LimitMEMLOCK=1G \
  "$xrt/bin/xrt-smi" examine
```

## Integrazione NixOS

Per lo sviluppo locale, sostituire il percorso con quello assoluto del
checkout. Per condividere la configurazione usare l'URL Git del proprio
repository una volta pubblicato. Il lock del flake fissa nixpkgs.

```nix
# Nel flake NixOS
inputs.ryzen-ai.url = "path:/percorso/assoluto/nix-ryzen-ai";

# Nell'elenco modules dell'host, con inputs in scope
modules = [
  inputs.ryzen-ai.nixosModules.default
  { hardware.amd-npu.enable = true; }
];
```

L'opzione è disattivata di default. Quando è attiva, il modulo carica
`amdxdna`, assegna il dispositivo al gruppo `render` con accesso per la
sessione locale, installa `xrt-combined` ed esporta `XILINX_XRT` e
`XRT_PATH`. Per scegliere una propria derivazione usare
`hardware.amd-npu.package`. Non modifica i limiti PAM o il percorso
globale di caricamento delle librerie.

Dopo l'attivazione, il controllo seguente gira come utente dinamico con
accesso al gruppo render, senza rete e con limite di memoria bloccabile di
1 GiB. Non si avvia al boot. Se manca il dispositivo, systemd salta il test.
Controllare che nell'output compaia realmente la NPU.

```bash
sudo systemctl start amd-npu-examine.service
journalctl -b -u amd-npu-examine.service
```

Per altre applicazioni, configurare il limite nel servizio che esegue
l'inferenza. Un servizio utente non può superare il limite rigido ereditato.
Il solo XRT non cambia il dispositivo scelto dalle applicazioni ONNX.

## Pacchetti

| Output | Funzione |
|---|---|
| `xrt` | Runtime Xilinx e strumenti |
| `xrt-plugin-amdxdna` | Plugin del driver XDNA in spazio utente |
| `xrt-combined`, `default` | Runtime e plugin nello stesso percorso. Usare questo output per il linking dei client. |
| `ryzen-ai-probe` | [Prova ONNX separata](pkgs/ryzen-ai-probe/README.md) con runtime AMD fornito localmente e accettazione esplicita dei termini |

## Origine e licenze

Le ricette e patch in `pkgs/xrt*` derivano da
[noamsto/nix-amd-ai, commit 4d9cbca](https://github.com/noamsto/nix-amd-ai/tree/4d9cbca3f1cad97b5b01a0ba669c111c48b5863c/pkgs).
La licenza MIT originale è in [LICENSE](LICENSE). Sono stati aggiunti un
modulo ridotto, la diagnostica e un wrapper per `xrt-smi` che trova il
plugin nello stesso prefisso di XRT. Le licenze delle dipendenze restano
quelle dei rispettivi progetti [XRT](https://github.com/Xilinx/XRT) e
[XDNA](https://github.com/amd/xdna-driver). I termini AMD del runtime
opzionale sono distinti. Non pubblicare quel pacchetto o le sue dipendenze
in cache o immagini distribuite dal progetto.

## Uso da un repository privato

Con una chiave SSH abilitata su GitHub si può usare il flake su altre
macchine autorizzate. Il lock del progetto consumatore fissa il commit.

```nix
inputs.ryzen-ai.url = "git+ssh://git@github.com/AttilioGreco/nix-ryzen-ai.git?ref=main";
```

Per un tag sostituire `ref=main` con `ref=refs/tags/v0.1.0` dopo la prima
release. Le credenziali rimangono fuori dal flake e dallo store.

## Release e contributi upstream

La CI esegue `nix flake check` su main, pull request e tag v*. Verifica
modulo e layout del runtime open source. La prova hardware e il pacchetto
ONNX proprietario rimangono locali. Una release richiede un tag nel formato
vMAJOR.MINOR.PATCH, controlli superati e repository privato. GitHub genera
gli archivi dei sorgenti. Non vengono caricati binari o cache.

Per esempio, per pubblicare la prima release da un commit verificato di main:

```bash
git tag -a v0.1.0 -m 'Initial XRT and XDNA module'
git push origin refs/tags/v0.1.0
```

L'inclusione in [nixpkgs](https://github.com/NixOS/nixpkgs/blob/master/CONTRIBUTING.md)
richiede una proposta pubblica distinta. Si possono proporre le ricette di
XRT e del plugin con sorgenti upstream pubblici, conservando attribuzioni
e patch. Il repository di sviluppo può restare privato. Controllare prima
eventuali PR esistenti, seguire le convenzioni di pkgs/by-name, indicare
un manutentore e allegare i risultati delle build e dei test hardware.
Valutare il modulo NixOS separatamente dopo la disponibilità dei pacchetti.
