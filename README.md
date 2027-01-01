<p align="center">
  <img src="assets/icon.svg" alt="dbdump icon" width="120">
</p>

<h1 align="center">unified-db-dump</h1>

[![Bash 4.4+](https://img.shields.io/badge/bash-4.4%2B-4EAA25?logo=gnubash&logoColor=white)](https://www.gnu.org/software/bash/)
[![PostgreSQL](https://img.shields.io/badge/PostgreSQL-supported-4169E1?logo=postgresql&logoColor=white)](engines/postgres.sh)
[![Made with gum](https://img.shields.io/badge/made%20with-gum-FF5FAF)](https://github.com/charmbracelet/gum)

Dump any remote database over SSH with one command. All connection settings live in one `.env` file, and the dump is saved in the folder you are in.

```console
$ dbdump uat
✔ Connected to my-uat-server
✔ Using database shop
🌎 Dumping shop from my-uat-server...
╭───────────────────────────────────────────────────────────────────╮
│  ✔ uat dumped                                                     │
│  Engine  postgres                                                 │
│  Size    156M                                                     │
│  Time    24s                                                      │
│  Folder  /home/you/backups                                        │
│  File    uat_postgres_shop_dbdump_2027-01-01_123348_a1b2c3d4.sql  │
╰───────────────────────────────────────────────────────────────────╯
```

**Contents:** [Features](#features) · [How it works](#how-it-works) · [Prerequisites](#prerequisites) · [Quick start](#quick-start) · [Configuration](#configuration) · [Usage](#usage) · [Add a new database type](#add-a-new-database-type) · [Security](#security) · [Troubleshooting](#troubleshooting) · [Development](#development) · [License](#license)

## Features

- Dumps databases that run in Docker on a server, and databases such as AWS RDS that only a server can reach.
- Needs nothing extra on the server: no script, no agent, no dump file left behind.
- Reads the database name, user and password from the container in Docker mode.
- Writes the `.env` block for you: `dbdump --add` asks one question at a time.
- Deletes the unfinished file when a dump fails, is cut short, or is stopped with Ctrl-C.
- Puts the tag, engine, database, date and a SHA-256 prefix in every file name.
- Keeps each database type in its own file under `engines/`. PostgreSQL is supported today.

## How it works

```mermaid
flowchart LR
    subgraph computer [Your computer]
        dbdump[dbdump]
        file[(dump file)]
    end
    subgraph server [Server]
        container[Database container]
    end
    rds[(AWS RDS)]
    dbdump -- "Docker mode: SSH, then docker exec" --> container
    dbdump -- "RDS mode: SSH tunnel through the server" --> rds
    dbdump --> file
```

| Mode | Used when | Where the dump program runs |
|---|---|---|
| Docker | `<TAG>_CONTAINER` is set | inside the container |
| RDS | `<TAG>_CONTAINER` is not set | on your computer, through an SSH tunnel |

RDS mode works for any database host that the server can reach. For PostgreSQL, that host must accept SSL connections.

## Prerequisites

Install these on your own computer:

| Tool | Needed for |
|---|---|
| [`gum`](https://github.com/charmbracelet/gum) | the menu, spinner and result box |
| `ssh` | the connection to the server |
| `bash` 4.4 or newer | the script (macOS comes with 3.2) |
| `pg_dump` | PostgreSQL in RDS mode; its major version must be the same as the database or newer |

<details>
<summary>Arch Linux</summary>

```bash
sudo pacman -S gum openssh postgresql-libs
```

</details>

<details>
<summary>Debian and Ubuntu</summary>

`gum` comes from the Charm repository:

```bash
sudo mkdir -p /etc/apt/keyrings
curl -fsSL https://repo.charm.sh/apt/gpg.key | sudo gpg --dearmor -o /etc/apt/keyrings/charm.gpg
echo "deb [signed-by=/etc/apt/keyrings/charm.gpg] https://repo.charm.sh/apt/ * *" | sudo tee /etc/apt/sources.list.d/charm.list
sudo apt update && sudo apt install gum openssh-client postgresql-client
```

</details>

<details>
<summary>Fedora</summary>

```bash
sudo dnf install gum openssh-clients postgresql
```

</details>

<details>
<summary>macOS (not tested yet)</summary>

```bash
brew install gum bash libpq
brew link --force libpq
```

</details>

You also need:

- A `Host` entry in `~/.ssh/config` for each server. Check it with `ssh <host>`.
- In Docker mode, an SSH user that can run `docker` without `sudo`.

## Quick start

1. Clone the project:

   ```bash
   git clone https://github.com/mdhasnainali/unified-db-dump.git
   cd unified-db-dump
   ```

2. Add an alias. Run this inside the project folder, then open a new terminal. Use `~/.bashrc` if your shell is bash.

   ```bash
   echo "alias dbdump='$PWD/dbdump'" >> ~/.zshrc
   ```

   The alias is required because the `sqlite` package on some systems has its own `dbdump` command. `type dbdump` must show this project folder.

3. Add your first database. This creates `.env` if it does not exist:

   ```bash
   dbdump --add
   ```

4. Dump it:

   ```bash
   dbdump
   ```

If a teammate gave you a ready `.env`, put it in the project folder, run `chmod 600 .env`, and skip step 3.

## Configuration

`dbdump --add` adds a database, and `dbdump --edit` opens `.env` in your editor (`$EDITOR`, or `vi` if that is not set).

Each database has one block in `.env`. The start of each variable name is the tag. In `.env`, use capital letters and `_`. On the command line, `prod-eu`, `prod_eu` and `PROD_EU` all work. File names use `prod-eu`.

```bash
# PostgreSQL in Docker
UAT_SSH=my-uat-server
UAT_CONTAINER=postgres

# PostgreSQL on AWS RDS
PROD_EU_SSH=my-prod-server
PROD_EU_DB_HOST=mydb.xxxx.eu-west-1.rds.amazonaws.com
PROD_EU_DB_NAME=mydb
PROD_EU_DB_USER=postgres
PROD_EU_DB_PASSWORD='change-me'
```

| Variable | Docker mode | RDS mode | Value |
|---|---|---|---|
| `<TAG>_SSH` | required | required | `Host` name from `~/.ssh/config` |
| `<TAG>_ENGINE` | optional | optional | database type; default `postgres` |
| `<TAG>_CONTAINER` | required | leave out | container name on the server |
| `<TAG>_DB_HOST` | not used | required | database host, as the server sees it |
| `<TAG>_DB_PORT` | not used | optional | default is the normal port of the engine |
| `<TAG>_DB_NAME` | optional | required | default in Docker mode is read from the container |
| `<TAG>_DB_USER` | optional | required | default in Docker mode is read from the container |
| `<TAG>_DB_PASSWORD` | not used | required | use single quotes, so that `$` and `#` are safe |

## Usage

```bash
dbdump          # choose a database from a menu
dbdump uat      # dump this database now
dbdump --add    # add a database to .env
dbdump --edit   # open .env in your editor
dbdump --help   # show the usage and all your databases
```

### File names

```text
<tag>_<engine>_<database>_dbdump_<date>_<time>_<hash>.<extension>
uat_postgres_shop_dbdump_2027-01-01_123348_a1b2c3d4.sql
```

The date and time are the local time on your computer when the dump started. Special characters in the database name become `-`.

The hash is the first 8 characters of the file's SHA-256. To check that a file is not changed or damaged, compare it with the output of `sha256sum <file>` (`shasum -a 256 <file>` on macOS).

### Restore

Restore a PostgreSQL dump into an empty database:

```bash
psql -v ON_ERROR_STOP=1 -d my_empty_db -f uat_postgres_shop_dbdump_2027-01-01_123348_a1b2c3d4.sql
```

`pg_dump` does not save PostgreSQL users (roles). Create them before you restore.

## Add a new database type

Each database type is one file in `engines/`. The main script does not change.

1. Copy `engines/postgres.sh` to `engines/<name>.sh`. Use lower case for the name.
2. Change these values:

   | Name | What it holds |
   |---|---|
   | `engine_port` | normal port of the database |
   | `engine_client` | dump program that RDS mode needs on your computer |
   | `engine_extension` | file extension, such as `sql` |
   | `engine_end_marker` | text that the dump program writes at the end of a complete dump, or `""` if it has none |
   | `engine_container_database` | shell code, run in the container, that prints the database name |
   | `engine_container_dump` | shell code, run in the container, that writes the dump to standard output; `$1` is the user (can be empty) and `$2` is the database |
   | `engine_tunnel_dump` | function, run on your computer, that writes the dump to standard output; it connects to `127.0.0.1` on `$local_port` with `$db_user`, `$db_password` and `$db_name` |

3. Set `<TAG>_ENGINE=<name>` in `.env`.
4. Add the dump program to [Prerequisites](#prerequisites).

The dump code must return an error status when the dump fails. Without an end marker, a cut dump is found only by that status.

## Security

- `.env` holds passwords. Keep it at mode `600`, and share it only through a password manager.
- `.env` runs as shell code. Use only a file that you trust.
- Dump files hold real data and are not encrypted. They are created with mode `600`.
- Git ignores `.env` and all dump files.
- In RDS mode, PostgreSQL connections use SSL, but the server certificate is not checked.

Do not run migrations during a PostgreSQL dump. `ALTER TABLE` waits until the dump ends, and new queries on that table wait behind it.

## Troubleshooting

| Message | Fix |
|---|---|
| `Usage: dbdump DATABASE ?SCHEMA? ?TABLE?` | This is the `sqlite` command. Add the alias from [Quick start](#quick-start). |
| `cannot connect to <host>` | Run `ssh <host>` and fix that first. |
| `No such container` | Run `docker ps` on the server and copy the name to `<TAG>_CONTAINER`. |
| `permission denied` from Docker | The SSH user cannot run `docker` without `sudo`. Ask the server admin for access. |
| `server version mismatch` | Your `pg_dump` is older than the database. Install a newer one. |
| `Address already in use` | The random local port is taken. Run the command again. |
| `bad name in .env` | Use only capital letters, numbers and `_`: `PROD_EU_SSH`, not `PROD-EU_SSH`. |
| `unknown engine` | `<TAG>_ENGINE` has no matching file in `engines/`. |

## Development

```bash
./test_dbdump.sh
```

The test works offline with a fake `ssh` and prints `ok`. Run it before you open a pull request.

## License

[MIT](LICENSE)
