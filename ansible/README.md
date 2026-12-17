# Ansible Three-Tier Application

This project uses Ansible to configure a small application across three servers. It demonstrates inventories, passwordless SSH, variables, reusable roles, Jinja2 templates, handlers, and application validation.

## Architecture

```text
Control node --SSH--> web1, app1, db1

Browser/curl --HTTP :80--> web1 (Nginx)
                           --> app1 (Flask :8000)
                               --> db1 (PostgreSQL :5432)
```

The control node is the machine where Ansible commands are run. The managed servers are `web1`, `app1`, and `db1`. Nginx forwards requests to Flask. Flask checks PostgreSQL and displays the connection result.

## Project structure

```text
ansible-three-tier-lab/
|-- ansible.cfg
|-- inventory/
|   |-- hosts.ini
|   |-- hosts.ini.example
|   |-- group_vars/
|   |   |-- web.yml
|   |   |-- app/main.yml
|   |   `-- database/
|   |       |-- main.yml
|   |       `-- vault.yml
|   `-- host_vars/web1.yml
|-- playbooks/
|   |-- deploy-three-tier.yml
|   |-- deploy-database.yml
|   |-- deploy-application.yml
|   |-- deploy-web-role.yml
|   |-- facts.yml
|   |-- directory.yml
|   |-- loop.yml
|   |-- webserver.yml
|   |-- site.yml
|   |-- nginx-handler.yml
|   `-- templates/
|       |-- index.html.j2
|       `-- lab-site.conf.j2
|-- roles/
|   |-- web/{defaults,handlers,tasks,templates}/
|   |-- application/{defaults,handlers,tasks,templates}/
|   `-- database/{defaults,handlers,tasks}/
|-- requirements.yml
`-- README.md
```

`ansible.cfg` selects `inventory/hosts.ini` and `roles/`. The combined playbook runs the database, application, and web roles in that order.

`deploy-three-tier.yml` is the assignment deployment. The other playbooks are
optional: the three `deploy-*.yml` files run one tier at a time, while `facts`,
`directory`, `loop`, `webserver`, `site`, and `nginx-handler` demonstrate
individual Ansible features. The `templates/` files are used by the `site` and
`nginx-handler` exercises. Note that `nginx-handler.yml` writes the same Nginx
configuration path as the web role; rerun the main deployment after that
exercise to restore the application proxy.

## Inventory and SSH

`inventory/hosts.ini` groups hosts as `[web]`, `[app]`, and `[database]`. Each entry supplies the host address, SSH user, and private-key path. Keep the real inventory and private key on the control node; publish only the example inventory.

For passwordless SSH, make a key on the control node if you do not already have one, then install its public key for each managed host:

```bash
ssh-keygen -t ed25519 -f ~/.ssh/ansible_lab_ed25519
ssh-copy-id -i ~/.ssh/ansible_lab_ed25519.pub <ssh-user>@<server-address>
ssh -i ~/.ssh/ansible_lab_ed25519 <ssh-user>@<server-address>
```

Repeat the `ssh-copy-id` and connection test for all three servers. Never copy or commit the private key.

## Variables and templates

- `group_vars/database/main.yml` contains the database name, app user, PostgreSQL address, and app host address.
- `group_vars/app/main.yml` contains the Flask port and database connection settings. The password is read from the encrypted `group_vars/database/vault.yml` file.
- `group_vars/web.yml` points Nginx to the application host and port.
- `group_vars/web.yml` also supplies the title and message for the optional
    static-page exercise.
- `host_vars/web1.yml` provides the web host's server name and overrides the
    exercise page title for that host.
- Role defaults contain simple service and package settings.

The application Jinja2 template is rendered to `/usr/local/bin/three-tier-app.py`. The environment template supplies database settings to systemd; the deployed file is root-owned with mode `0600`, and Ansible hides its task output. The Nginx template uses variables for its listen port and Flask upstream.

## Role tasks

There are 16 main tasks: six database, five application, and five web tasks. The 9-12 target is a guideline; these remain separate because combining package installation, service management, network access, and database creation into shell commands would be harder to learn and less reliable.

**Database role**

1. Install PostgreSQL, its Python driver, and `acl` for privilege escalation to the PostgreSQL account.
2. Start PostgreSQL and enable it at boot.
3. Set PostgreSQL to listen on localhost and its private server address.
4. Allow only the application host to connect to the app database using SCRAM password authentication.
5. Create the application database user using the Vault-protected password.
6. Create the application database and assign it to that user.

**Application role**

1. Install Python, Flask, and the PostgreSQL driver.
2. Deploy the simple Flask script as a root-owned file.
3. Deploy the protected database environment file without logging its contents.
4. Install the systemd service template to run Flask as Ubuntu's unprivileged `www-data` user.
5. Reload systemd, then ensure the Flask service is enabled and running.

**Web role**

1. Install Nginx.
2. Remove Ubuntu's default site so it does not conflict with the proxy.
3. Render the Nginx reverse-proxy configuration from its Jinja2 template.
4. Validate the Nginx configuration with `nginx -t` before a reload.
5. Ensure Nginx is enabled and running.

## Handlers

- The database handler restarts PostgreSQL if its network configuration changes.
- The application handler reloads the systemd unit and restarts Flask when its script, environment, or service file changes.
- The web handler reloads Nginx when its configuration changes.

A handler runs only when a notifying task changes something. If several tasks notify the same handler in one play, it runs once at the end of that play.

## Run the deployment

Run commands from the project directory. Install the PostgreSQL collection used by the database role:

```bash
cd ~/ansible-three-tier-lab
ansible-galaxy collection install -r requirements.yml
```

Check SSH connectivity and playbook syntax, then deploy:

```bash
ansible all -m ansible.builtin.ping --ask-vault-pass
ansible-playbook --syntax-check --ask-vault-pass playbooks/deploy-three-tier.yml
ansible-playbook --ask-vault-pass --ask-become-pass playbooks/deploy-three-tier.yml
```

Ansible prompts for the Vault password and the managed user's sudo password. Enter them at the prompts; do not put passwords in commands or files that are committed.

## Validate

From the control node, use the address of `web1` from your local inventory:

```bash
curl --fail --show-error http://<web1-address>/
```

Expected response:

```text
Welcome to My Ansible Project
Database Connected
```

The Flask homepage runs `SELECT 1` to check the database connection. If the connection fails, it displays `Database connection failed` and returns HTTP 503. You can also send the request through Ansible from `web1`:

```bash
ansible web -m ansible.builtin.uri -a 'url=http://127.0.0.1/ return_content=true' --ask-vault-pass
```

After a successful deployment, a second playbook run should make few or no changes. Review the repository before publishing: do not commit the real inventory, SSH private key, or Vault password. The encrypted Vault file may be kept in the repository; its decryption password must remain private.
