# unified-db-dump

Dump any of your remote databases into the current folder with one command:

```bash
dbdump uat     # creates uat_postgres_mydb_dbdump_2027-01-01_123348_a1b2c3d4.sql
```

Supported database types: **Postgres**. To add another one, see [Add a new database type](#add-a-new-database-type).

A database can be in one of two places:

- **Docker:** it runs in a container on a server that you reach with SSH.
- **AWS RDS:** only the server can reach the database. `dbdump` opens an SSH tunnel through that server.

## Prerequisites

Install these on your own computer. The servers need nothing extra.

| Tool | Needed for |
|---|---|
| [`gum`](https://github.com/charmbracelet/gum) | the menu, the spinner and the result box |
| `ssh` | the connection to the server |
| `bash` 4.4 or newer | the script (macOS has 3.2, so install a newer one) |
| `pg_dump` | Postgres on RDS only; same major version as the database, or newer |

Arch Linux:

```bash
sudo pacman -S gum openssh postgresql-libs
```

macOS:

```bash
brew install gum bash libpq
brew link --force libpq
```

Fedora:

```bash
sudo dnf install gum openssh-clients postgresql
```

Debian and Ubuntu (`gum` comes from the Charm repository):

```bash
sudo mkdir -p /etc/apt/keyrings
curl -fsSL https://repo.charm.sh/apt/gpg.key | sudo gpg --dearmor -o /etc/apt/keyrings/charm.gpg
echo "deb [signed-by=/etc/apt/keyrings/charm.gpg] https://repo.charm.sh/apt/ * *" | sudo tee /etc/apt/sources.list.d/charm.list
sudo apt update && sudo apt install gum openssh-client postgresql-client
```

Check the tools:

```bash
gum --version && pg_dump --version && bash --version
```

You also need:

- A working `Host` entry in `~/.ssh/config` for each server. Test it with `ssh <host>`.
- For Docker servers, an SSH user that can run `docker` without `sudo`.

## Setup

1. Clone the project and create your config file:

   ```bash
   git clone https://github.com/mdhasnainali/unified-db-dump.git
   cd unified-db-dump
   install -m 600 .env.example .env
   ```

2. Edit `.env`. If a teammate gave you a ready `.env`, put it in this folder and run `chmod 600 .env`.

3. Add an alias. Run this inside the project folder (use `~/.bashrc` if your shell is bash), then open a new terminal.
   The alias is required: some systems already have another `dbdump` command from the `sqlite` package, and the alias makes your shell use this one.

   ```bash
   echo "alias dbdump='$PWD/dbdump'" >> ~/.zshrc
   ```

   Check it with `type dbdump`. It must show this project folder. If you see `Usage: dbdump DATABASE ?SCHEMA? ?TABLE?`, the alias is missing.

## Configuration

Each database has one block in `.env`. The start of the variable name is the tag, in lower case, with `-` in place of `_`. For example, `PROD_EU_SSH` makes the tag `prod-eu`.

| Variable | Docker | RDS |
|---|---|---|
| `<TAG>_ENGINE` | optional, default `postgres` | optional, default `postgres` |
| `<TAG>_SSH` | required | required |
| `<TAG>_CONTAINER` | required | leave out |
| `<TAG>_DB_HOST` | not used | required |
| `<TAG>_DB_PORT` | not used | optional, default is the normal port of the engine |
| `<TAG>_DB_NAME` | optional, read from the container | required |
| `<TAG>_DB_USER` | optional, read from the container | required |
| `<TAG>_DB_PASSWORD` | not used | required |

`<TAG>_SSH` is the `Host` name from `~/.ssh/config`. Put passwords in single quotes.

## Usage

```bash
dbdump          # choose a database from a menu
dbdump uat      # dump this database now
dbdump --help   # show the usage and all your databases
```

The file name shows what is inside:

```text
<tag>_<engine>_<database>_dbdump_<date>_<time>_<hash>.<extension>
uat_postgres_mydb_dbdump_2027-01-01_123348_a1b2c3d4.sql
```

- The date and time are your computer's local time when the dump started.
- The hash is the first 8 characters of the file's SHA-256. Run `sha256sum <file>` (`shasum -a 256 <file>` on macOS). If the start does not match, the file was changed or damaged.
- In the database name, special characters become `-`.

The file is saved in the folder where you run the command. If the dump fails or you press Ctrl-C, no file is kept.

Restore a Postgres dump into an empty database:

```bash
psql -v ON_ERROR_STOP=1 -d my_empty_db -f uat_postgres_mydb_dbdump_2027-01-01_123348_a1b2c3d4.sql
```

`pg_dump` does not save Postgres users (roles). Create them first, or the restore stops with `role "..." does not exist`.

## Add a new database type

Each database type is one file in `engines/`. The main script does not change.

1. Copy `engines/postgres.sh` to `engines/<name>.sh`. Use lower case for the name.
2. Change these values:

   | Name | What it holds |
   |---|---|
   | `engine_port` | the normal port of the database |
   | `engine_client` | the dump program that RDS mode needs on your computer |
   | `engine_extension` | the end of the file name, such as `sql` |
   | `engine_end_marker` | text that the dump tool writes at the end of a complete dump; use `""` if it has none |
   | `engine_container_database` | shell code that prints the database name; it runs in the container |
   | `engine_container_dump` | shell code that writes the dump to standard output; it runs in the container; `$1` is the user (can be empty) and `$2` is the database |
   | `engine_tunnel_dump` | a function that writes the dump to standard output; it runs on your computer and connects to `127.0.0.1` on `$local_port` with `$db_user`, `$db_password` and `$db_name` |

3. Set `<TAG>_ENGINE=<name>` in `.env`.
4. Add the name to "Supported database types" and its dump program to "Prerequisites" in this file.

The dump code must end with an error status when the dump fails. Without an end marker, that status is the only check for a failed dump.

## Safety

- `.env` holds passwords and dumps hold real data. Git ignores `.env` and all dump files. Never commit them, and share `.env` only through a password manager.
- `.env` is run as shell code. Use only a `.env` file that you trust.
- Do not run migrations during a dump. `ALTER TABLE` must wait until the dump ends, and it then blocks other queries on that table.

## Test

```bash
./test_dbdump.sh     # offline, uses a fake ssh, prints "ok"
```
