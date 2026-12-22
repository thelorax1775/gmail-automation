# gmail-automation

A small Python script that keeps a Gmail account "active" by authenticating with the
Gmail API over OAuth 2.0 and making one lightweight read-only call. It is meant to be
run on a schedule (cron, systemd timer, Task Scheduler) so an otherwise idle account
shows regular API activity.

## Features

- OAuth 2.0 installed-app flow against the Gmail API (`gmail.readonly` scope)
- Caches the authorised token in `token.json` and renews it with its refresh token, so
  later runs need no browser
- A scheduled run never waits for a browser: if a manual login is needed it logs how to
  do it and exits 1
- YAML config for the client-secret and token file paths
- Makefile targets for venv setup, running and tests, all using the project's own venv

## Requirements

- Python 3.9+
- A Google Cloud project with the Gmail API enabled and an OAuth client of type
  "Desktop app"; download its JSON as `client_secret.json`
- A browser on the machine for the first login (the consent flow opens a local server)

## Install

```bash
make install
```

or manually:

```bash
python3 -m venv venv
./venv/bin/pip install -r requirements.txt
```

## Configuration

```bash
cp config.yaml.example config.yaml
```

| Key | Default | Meaning |
| --- | --- | --- |
| `client_secret_path` | `client_secret.json` | Path to the OAuth client JSON from Google Cloud Console |
| `token_path` | `token.json` | Where the authorised token is cached |

A relative path in either setting is taken from the folder `keep_alive.py` is in,
wherever you start the script from; an absolute path is used as it is. In both
settings `~` and environment variables are expanded first, so `~/.config/gmail/token.json`
and `$HOME/.config/gmail/token.json` both point at the file in your home folder.

`scopes` and `accounts` are not supported: the scope is always `gmail.readonly` and one
run covers the single account in `token_path`. If a config still has either key, the
script logs one warning that it is ignored and carries on.

The config file must be a YAML mapping. `{}` is enough and means "use the defaults". A
file that is empty, has only comments, is not valid YAML or holds something else (a
list, a plain string) stops the run with exit code 1 and one error line that names the
file and says what is wrong.

`config.yaml`, `client_secret.json` and `token.json` are gitignored. Never commit them.

The token file holds the refresh token and the OAuth client secret, which together give
read access to all mail in the account. The script always writes it owner-only (mode
`0600`, whatever the umask, also when an older, wider-readable file is already there)
and atomically: the new content goes to a temporary file in the same folder and is then
moved over the old one, so a crash partway leaves the previous token intact.
`client_secret.json` is yours to protect (`chmod 600 client_secret.json`).

If `token_path` is a symlink, the link is followed: the renewed token is written to the
file the link points at, and the link itself stays a link.

## Usage

```bash
make run
```

or:

```bash
./venv/bin/python keep_alive.py --config config.yaml
```

`make run` does exactly that, so both use the packages `make install` put into `venv`.

A relative `--config` path is looked up in the folder you run the command from, like any
other command-line path. So from another folder this works, with `my-config.yaml` in
that folder:

```bash
/path/to/gmail-automation/venv/bin/python /path/to/gmail-automation/keep_alive.py --config my-config.yaml
```

The paths inside the config are different: relative ones are taken from the script's
folder (see Configuration).

### First login

Run it once by hand, on a machine with a browser:

```bash
./venv/bin/python keep_alive.py --config config.yaml --interactive
```

A browser opens Google's consent page; after you approve, the token is saved to
`token_path`. The script waits at most 5 minutes for the login and then exits with an
error. The browser login only ever starts when you pass `--interactive` or when the
script is run from a terminal (standard input is a terminal).

### Scheduled runs

Schedule it daily, for example with cron:

```cron
0 9 * * * cd /path/to/gmail-automation && ./venv/bin/python keep_alive.py --config config.yaml
```

Later runs need no browser. The access token expires after about an hour; each run
renews it with the saved refresh token and writes the result back to `token_path`. Only
the token file is needed for that. If `token_path` is a symlink, the link is followed
and the renewed token is written to the file it points at; the link stays a link.

If Google rejects the refresh token (you revoked the app's access, changed the account
password in some cases, or the token expired, which happens after 7 days while the OAuth
consent screen is in "Testing" status), a manual login is needed again. A scheduled run
does not open a browser or wait for one: it logs one error saying a manual login is
needed and exits with code 1. Fix it by running the first-login command above once by
hand. The same happens if the token file is missing.

If Google itself has a temporary problem (an outage, a 5xx, a timeout), the refresh
fails with a retryable error. That is not a revoked login, so the run does not ask you
to log in again: it logs one error saying Google's service had a temporary problem and
that the next scheduled run will try again, and exits with code 1. The saved token
file is left untouched, so the next run can renew it normally.

If the token file exists but cannot be read (corrupted JSON or missing required fields
such as `refresh_token`), the script stops with exit code 1 and logs an error that names
the file and says how to fix it (delete the file and run the first-login command with
`--interactive`). The token file is never deleted or modified by the script.

If the token file holds valid JSON of the wrong shape (e.g. an array, null, a string or
a number instead of an object), the script stops with exit code 1 and logs an error that
names the file and says how to fix it (delete the file and run the first-login command
with `--interactive`). The token file is never deleted or modified by the script.

If `client_secret.json` is not valid JSON or does not contain a valid OAuth client
configuration for a "Desktop app", the script stops with exit code 1 and logs an error
that names the file and says how to fix it (download the OAuth client of type "Desktop
app" from Google Cloud Console and save it there). The client secrets file is never
modified by the script.

If `token_path` points to a folder that does not exist, the browser login is never
started: the script logs an error naming the missing folder and exits with code 1 before
any OAuth consent flow begins. Create the folder first, then run the first-login command.

## Updating

This is a plain script with no service to restart; an update is a checkout of the
new version in the folder it runs from.

```bash
git fetch --tags
git checkout <latest tag>          # e.g. the newest from: git tag --sort=-v:refname | head
./venv/bin/pip install -r requirements.txt
./venv/bin/python keep_alive.py --config config.yaml   # run once; expect exit code 0
```

Check the exit code with `echo $?`. Your `config.yaml`, `client_secret.json` and
`token.json` are gitignored and are not touched by a checkout. If no tag exists yet,
use `git checkout master && git pull`.

## Rollback

```bash
git checkout <previous tag>
./venv/bin/pip install -r requirements.txt
./venv/bin/python keep_alive.py --config config.yaml   # expect exit code 0
```

`token.json`, `client_secret.json` and `config.yaml` are untouched by a checkout, so
nothing needs restoring. There is no other data to back up: if `token.json` is ever
lost, one `--interactive` login (see First login) creates it again.

## Where it is deployed

Not recorded. The repository does not say where, or whether, a scheduled run exists,
and it is not on any homelab guest. Whoever schedules it should write the host and the
schedule here (for example `host X, cron 0 9 * * *, checkout in /path`). Until then,
treat the cron line under Scheduled runs as an example only.

## Status

Early prototype. The tests cover it against a fake Gmail; it has not been verified
against a real Google account. Known gaps:

- Only one account is supported: one run covers the single account whose token is in
  `token_path`. To cover more accounts, schedule one run per account, each with its own
  config and token file.

## Development

```bash
make install   # venv with requirements.txt and requirements-dev.txt (pytest, ruff)
make test      # runs ./check.sh
./check.sh      # ruff check . + pytest; exit 0 = healthy
```

`./check.sh` is the single health check, used by `make test` and CI. It uses `./venv`
(running `make install` first if it is missing), or `ruff` and `pytest` from `PATH` if
both are already installed. It needs no network, account or secrets.

The tests never contact Google and need no account, client secret or token: the Gmail
client is built from the API description bundled with `google-api-python-client` and
answers from canned HTTP replies, and `pytest-socket` (`--disable-socket` in
`pytest.ini`) fails any test that tries to open a network connection.

GitHub Actions (`.github/workflows/ci.yml`) runs `./check.sh` (`ruff check .` with rules in
`ruff.toml`, then `pytest`) on Python 3.9 and 3.15, plus `make install`, `make test` and a `make run`
that must get as far as the missing client secret, on every pull request and on every
push to `master`.

`requirements.txt` gives each package a lower bound and an upper bound below its next
major version. CI also runs the tests on Python 3.9 with exactly those lowest versions
(`uv pip install --resolution lowest-direct -r requirements.txt`), so the lower bounds
stay true.

## Versioning and releases

The `VERSION` file (semver, currently `0.1.0`) is the single source of the version;
`python keep_alive.py --version` prints it. To release:

1. Edit `VERSION` (for example `0.2.0`) and merge that change to `master` through a PR.
2. Tag the merge commit and push the tag: `git tag v0.2.0 && git push origin v0.2.0`
   (the tag is `v` plus the contents of `VERSION`).
3. To update or roll back an install: `git fetch --tags && git checkout v0.2.0`, then
   `pip install -r requirements.txt`.

## License

MIT, see [LICENSE](LICENSE).
