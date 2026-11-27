\# Zabbix 8.0 LTS na Debianu 13 (Vagrant + MariaDB)



Autor: Matyáš Kozák



Reprodukovatelná instalace Zabbix serveru 8.0 LTS ve virtuálním stroji Debian 13. VM vytváří Vagrant (VirtualBox), instalaci provádí shell skript spuštěný jako Vagrant provisioning. Na stejném stroji běží MariaDB, Apache, Zabbix server, webové rozhraní a Zabbix Agent 2.



\## Obsah repozitáře



| Cesta | Popis |

|---|---|

| `Vagrantfile` | Definice VM (box `bento/debian-13`, 2 CPU, 2 GB RAM, přesměrování portů) |

| `provision/provision.sh` | Provisioning skript (instalace a konfigurace Zabbixu) |

| `provision/zabbix.conf.php.tpl` | Šablona konfigurace webového rozhraní (bez PHP wizardu) |

| `Zabbix/export/` | Export hosta `sposdk.cz` použitý pro monitoring TLS/SSL certifikátu |

| `Images/` | Snímky obrazovky k ověření |



> Pokud leží `Vagrantfile` v podsložce (např. `Vagrant/`), spouštějte všechny příkazy `vagrant` z ní.



\## Předpoklady



\- VirtualBox a Vagrant nainstalované na hostiteli

\- Git

\- min. 2 CPU a 2 GB volné RAM pro VM (parametry jsou v `Vagrantfile`)

\- volný port `8080` na hostiteli

\- připojení k internetu (stahuje se box, repozitář Zabbixu a balíčky)



\## Spuštění



```bash

git clone https://github.com/sposdknl/asaka-ghost-osy-2026-zbx8-inst.git

cd srv01

vagrant up

```



Další příkazy:



```bash

vagrant ssh          # přihlášení do VM

vagrant provision    # opakované spuštění provisioningu

vagrant destroy -f   # smazání VM

```



\### Předání hesel



Hesla nejsou v repozitáři ani v historii Gitu. Předávají se při spuštění přes proměnné prostředí:



```powershell

\# PowerShell

$env:ZBX\_DB\_PASSWORD='Heslo123'; $env:ZBX\_SERVER\_NAME='kozakm'; vagrant up

```



```bash

\# Linux / macOS

ZBX\_DB\_PASSWORD='Heslo123' ZBX\_SERVER\_NAME='kozakm' vagrant up

```



\- `ZBX\_DB\_PASSWORD`: heslo databázového uživatele `zabbix`. Pokud není zadáno, skript si při prvním spuštění vygeneruje náhodné heslo a uloží ho uvnitř VM do `/root/.zabbix\_db\_password` (práva 600). Při dalším `vagrant provision` se použije uložené heslo.

\- `ZBX\_SERVER\_NAME`: název zobrazený v záhlaví webového rozhraní.



Skript heslo zapisuje do `/etc/zabbix/zabbix\_server.conf` a `/etc/zabbix/web/zabbix.conf.php` uvnitř VM.



\## Popis řešení



1\. Přidá se oficiální repozitář Zabbix 8.0 pro Debian 13 (balíček `zabbix-release`).

2\. Nainstalují se `mariadb-server`, `zabbix-server-mysql`, `zabbix-frontend-php`, `zabbix-apache-conf`, `zabbix-sql-scripts` a `zabbix-agent2`. Balíčky Zabbixu z výchozího repozitáře Debianu se nepoužívají.

3\. Vytvoří se databáze `zabbix` (`utf8mb4`) a uživatel `zabbix` s právy pouze k této databázi.

4\. Počáteční schéma a data se importují jen tehdy, když je databáze prázdná, takže opakovaný `vagrant provision` databázi nezničí.

5\. Do `zabbix\_server.conf` se zapíše heslo k databázi a ze šablony se vygeneruje `/etc/zabbix/web/zabbix.conf.php`, takže není třeba procházet PHP wizard.

6\. Povolí a spustí se služby `mariadb`, `zabbix-server`, `zabbix-agent2` a `apache2`. Skript při chybě (`set -euo pipefail`) i při neběžící službě končí nenulovým kódem.



Parametry VM: 2 CPU, 2 GB RAM. `<Pokud jste je měnil(a), napište jak a proč.>`



\## Adresa webového rozhraní



\*\*http://127.0.0.1:8080/zabbix\*\*



Port 80 ve VM je přesměrován na port 8080 hostitele, a to jen na `127.0.0.1`. Výchozí přihlášení je `Admin` / `zabbix`, heslo je potřeba po prvním přihlášení změnit.



\## Postup ověření



1\. \*\*Web s vlastním názvem serveru\*\*: v záhlaví je název kozakm.

&#x20;  !\[Web](Images/1.png)

2\. \*\*Místní host a aktuální data\*\*: host Zabbix server má přiřazenou šablonu pro agenta, v \*Monitoring → Latest data\* jsou aktuální hodnoty z agenta.

&#x20;  !\[Latest data](Images/2.png)

3\. \*\*Monitoring certifikátu sposdk.cz\*\*: host `sposdk.cz` naimportován z `Zabbix/export/`, v \*Latest data\* jsou hodnoty TLS/SSL certifikátu.

&#x20;  !\[Certifikát](Images/3.png)

4\. \*\*Běh služeb\*\*: ve VM `systemctl is-active mariadb zabbix-server zabbix-agent2 apache2` vrací čtyřikrát `active`.

&#x20;  !\[Služby](Images/4.png)



\## Import hosta sposdk.cz



V `Zabbix/export/` jsou tři soubory se stejným obsahem v různých formátech (vybraný JSON)

Import: \*Data collection → Hosts → Import\*, s povoleným vytvořením a aktualizací hostů, šablon a položek.



Po importu je u hosta nastaven interface agenta na `127.0.0.1:10050` a makro `{$CERT.WEBSITE.HOSTNAME}` na `sposdk.cz`.



\## Řešení potíží



\- \*\*`vagrant up` končí chybou „The SSH connection was unexpectedly closed by the remote end“.\*\*

&#x20; VM nastartovala (přihlašovací obrazovka v GUI režimu, `vb.gui = true`), ale Vagrant se k ní nepřipojil. Příčinou bývá konflikt VirtualBoxu s Hyper-V/WSL2 na Windows nebo pomalý první start. Postup řešení: ověřit v GUI, že SSH ve VM běží (`systemctl status ssh`), zvýšit `config.vm.boot\_timeout`, případně vypnout Hyper-V (`bcdedit /set hypervisorlaunchtype off`) a restartovat počítač. `<Doplňte, co pomohlo vám.>`

\- \*\*Webové rozhraní nereaguje.\*\*

&#x20; Zkontrolovat, že adresa obsahuje cestu `/zabbix` a protokol `http`, že služby jsou `active`, že `curl -I http://localhost/zabbix/` uvnitř VM odpovídá a že `vagrant port` ukazuje přesměrování `80 => 8080`.

\- \*\*Host `sposdk.cz` není v seznamu hostů po importu.\*\*

&#x20; Je nutné resetovat filtr v seznamu hostů, zkontrolovat červenou hlášku při importu a použít soubor, který opravdu obsahuje host. U importovaného hosta je potřeba nastavit interface agenta na `127.0.0.1:10050` a ověřit makra šablony pro certifikát.

\- \*\*Šablona agenta při změně na hostovi.\*\*

&#x20; Při výměně šablony se používá \*Unlink and clear\*, aby nevznikly duplicitní položky.

\- `<Další potíže, na které jste narazil(a).>`



\## Ověření z čistého stavu



```bash

vagrant destroy -f

vagrant up

```



Po doběhnutí je web dostupný na `http://127.0.0.1:8080/zabbix` bez ruční instalace a bez PHP wizardu.

