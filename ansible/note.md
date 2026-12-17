# Ansible Notes: A Practical Guide

This note is meant to be read beside the lab, not memorized. Ansible makes
more sense when you connect each idea to a host and then run a playbook twice:
first to make a change, and again to see that the host is already correct.

The examples use the three-tier lab:

```text
Control node --SSH--> web1, app1, db1
Client --HTTP:80--> web1/Nginx --HTTP:8000--> app1/Flask+Gunicorn
                                              app1 --TCP:5432--> db1/PostgreSQL
```

The deployment is built, and the full playbook has been rerun with zero
changes. The advanced sections below describe syllabus topics to practise
next; they are not all part of this capstone yet.

## 1. What Ansible is

Ansible is an automation tool. You describe the desired result, such as
"Nginx is installed and running," and Ansible connects to a machine and makes
that result true.

The computer where you run Ansible is the **control node**. The computers it
manages are **managed nodes**. For this lab, the control node is Ubuntu in WSL,
and the managed nodes are `web1`, `app1`, and `db1`.

Ansible normally connects to Linux hosts over SSH. It does not need a
permanent Ansible agent on each Linux host. For most modules, the managed host
needs Python; Ansible transfers a small temporary module, runs it remotely,
and reads the result. The `raw` module is an exception and can run before
Python is installed.

The core picture is:

```text
inventory = where to connect
playbook  = what should be true
module    = how one task makes it true
```

## 2. How a playbook run works

1. Ansible reads configuration such as `ansible.cfg`.
2. It loads inventory hosts, groups, and variables.
3. A play selects hosts with `hosts:`.
4. Ansible connects to those hosts and, by default, gathers facts.
5. It runs tasks in order. Each task calls a module with arguments.
6. The module reports success, failure, and whether it changed anything.
7. Handlers that were notified run at the handler point, normally at the end
   of the play.

Plays in one playbook run in file order. In the capstone, the database play is
first, then the application play, then the web play. Hosts selected by one
play can be used by a later play.

## 3. Inventory: naming and reaching machines

An inventory records hosts, groups, and connection details. A host alias is
the name Ansible uses; `ansible_host` is the network address:

```ini
[web]
web1 ansible_host=192.0.2.10 ansible_user=ansible

[app]
app1 ansible_host=192.0.2.11 ansible_user=ansible

[database]
db1 ansible_host=192.0.2.12 ansible_user=ansible
```

The addresses above are documentation-only examples. The real addresses,
usernames, and SSH key paths live in the local `inventory/hosts.ini`.

Groups let one play target several hosts together:

```yaml
- name: Configure the application tier
  hosts: app
```

Useful inventory checks:

```bash
ansible-inventory --graph
ansible-inventory --list
ansible web --list-hosts
```

The inventory graph shows the groups and their members without running tasks.
Protect local inventory details when publishing a project. This lab uses a
static INI inventory; dynamic inventory plugins can discover hosts from a
provider or external source.

## 4. Passwordless SSH

Ansible uses SSH keys so deployments do not need an interactive SSH password
for every host. The private key stays on the control node; only its public key
is installed on managed nodes.

```bash
ssh-keygen -t ed25519 -f ~/.ssh/ansible_lab_ed25519
ssh-copy-id -i ~/.ssh/ansible_lab_ed25519.pub user@host
ssh -i ~/.ssh/ansible_lab_ed25519 user@host
```

Use the real username and address for each VM. Never put the private key in
inventory or source control. The `ansible.builtin.ping` module checks Ansible
connectivity; it is not an ICMP ping:

```bash
ansible all -m ansible.builtin.ping
```

## 5. Configuration: `ansible.cfg`

Ansible looks for configuration in several places. A project-local
`ansible.cfg` keeps lab defaults with the project:

```ini
[defaults]
inventory = ./inventory/hosts.ini
roles_path = ./roles
```

Run Ansible from the project directory so it finds this file. It supplies the
default inventory and tells Ansible where the project roles live.

## 6. YAML: the playbook format and anchors

YAML uses indentation to show structure. Use spaces, not tabs. A mapping is a
key and value; a list item starts with `-`:

```yaml
name: example
packages:
  - nginx
  - python3
enabled: true
```

Quote values when YAML punctuation could be misread, and quote file modes so
they remain strings:

```yaml
mode: "0644"
line: "listen_addresses = '{{ database_listen_addresses }}'"
```

YAML anchors and aliases can reuse a mapping:

```yaml
- name: Example play
  hosts: web
  vars:
    apt_cache: &apt_cache
      update_cache: true
      cache_valid_time: 3600
  tasks:
    - name: Install Nginx
      ansible.builtin.apt:
        name: nginx
        state: present
        <<: *apt_cache
```

Anchors reduce repeated YAML, but use them only when they make a file clearer.
They are a convenience, not a replacement for readable role defaults.

## 7. Playbooks, plays, tasks, and modules

A **playbook** is a YAML file. A **play** selects hosts. A **task** is one
named action. A **module** performs that action.

```yaml
---
- name: Prepare the web tier
  hosts: web
  become: true
  tasks:
    - name: Ensure Nginx is installed
      ansible.builtin.apt:
        name: nginx
        state: present
```

`become: true` means tasks use privilege escalation, usually `sudo`. It does
not store or provide the sudo password. Use `--ask-become-pass` when needed.

Prefer fully qualified module names such as `ansible.builtin.apt`. Modules
express the desired state and usually know whether a change is needed.

## 8. Ad hoc commands

An ad hoc command runs one module without saving a playbook. It is useful for
quick checks:

```bash
ansible all -m ansible.builtin.ping
ansible app -m ansible.builtin.setup -a 'filter=ansible_distribution*'
ansible app -m ansible.builtin.wait_for -a 'host=DB_ADDRESS port=5432 timeout=5'
```

Use an ad hoc command for a one-time question, not as the permanent record of
how to configure a server. Put repeatable work in a role or playbook.

## 9. Facts

Facts are information Ansible gathers about a managed host: operating system,
addresses, memory, devices, and more. They are available as variables:

```yaml
{{ ansible_facts.distribution }}
{{ ansible_facts.distribution_version }}
```

Fact gathering is enabled by default for a play. Set `gather_facts: false`
when a play does not need facts. The setup module can gather them directly:

```bash
ansible app -m ansible.builtin.setup -a 'filter=ansible_distribution*'
```

Ansible may warn that it discovered a Python interpreter. This is
informational unless a task fails; set `ansible_python_interpreter` in
inventory if the project needs a fixed interpreter path.

## 10. Variables and precedence

Variables keep a value in one place and make tasks reusable. The lab uses:

- **Role defaults** in `roles/<role>/defaults/main.yml`: reusable, low-priority
  starting values, such as package names and service ports.
- **Role vars** in `roles/<role>/vars/main.yml`: role-specific values with
  higher precedence; use sparingly when users should not override a value.
- **Group vars** in `inventory/group_vars/`: shared values for a group, such
  as web backend settings or database configuration.
- **Host vars** in `inventory/host_vars/`: values for one inventory host.
- **Play/task vars**: values scoped to a play or task.
- **Extra vars** from `-e`: one-run overrides with very high precedence.

For example:

```yaml
application_port: 8000
application_bind_address: "{{ ansible_host }}"
```

Ansible has a detailed precedence order. A helpful simplified rule is:
role defaults are easy to override; host-specific values override group
values; extra vars usually win over other sources. If a value is surprising,
inspect the inventory and the variable's source instead of guessing.

```bash
ansible-inventory --host app1 --ask-vault-pass
ansible-playbook playbooks/deploy-web-role.yml --ask-become-pass \
  -e '{"site_title":"Temporary title"}'
```

The app's group variables reference the database host through `hostvars` and
the `database` inventory group. That lets the application use the database
host's address and shared settings instead of copying them.

## 11. Idempotency and task results

Idempotency means that applying the same desired state again does not keep
changing the machine. For example, `apt` with `state: present` installs a
package once; later runs report `ok`.

- `ok`: task succeeded and no change was required.
- `changed`: Ansible made a change.
- `failed`: a task could not complete.
- `unreachable`: Ansible could not connect.
- `skipped`: a condition did not match.

In the capstone, the first application deployment changed packages, users,
templates, and the service. After the system was correct, the full
three-tier playbook reported `changed=0`.

Raw `command` tasks are not automatically idempotent. Mark a known read-only
check as unchanged:

```yaml
- name: Validate Nginx syntax
  ansible.builtin.command:
    cmd: nginx -t
  changed_when: false
```

## 12. Common modules from the lab

| Module | What it is good for |
|---|---|
| `ansible.builtin.apt` / `yum` | Install packages on Debian/Ubuntu or Red Hat-family systems. |
| `ansible.builtin.file` | Ensure a file, directory, link, owner, or mode. |
| `ansible.builtin.template` | Render a Jinja template and install the result. |
| `ansible.builtin.service` / `systemd_service` | Start, stop, enable, or restart a service. |
| `ansible.builtin.user` / `group` | Manage Linux accounts and groups. |
| `ansible.builtin.lineinfile` | Ensure a particular line exists in a config file. |
| `ansible.builtin.command` | Run a command without shell expansion. Prefer a module when one exists. |
| `ansible.builtin.shell` | Run a shell command when pipes, redirection, or shell syntax are required. |
| `ansible.builtin.raw` | Run a command without requiring Python on the remote host. |
| `ansible.builtin.script` | Copy and run a local script on a remote host. |
| `ansible.builtin.uri` | Make HTTP requests for application and endpoint validation. |
| `ansible.builtin.wait_for` | Wait for a port or other condition to become ready. |
| `community.postgresql.*` | Manage PostgreSQL users, databases, and access rules. |

Use `command` rather than `shell` unless shell features are actually needed.
Avoid command modules for work an Ansible module already models.

## 13. Templates and Jinja2

A template is a file with placeholders that Ansible renders on the control
node before copying the finished file to a managed host:

```jinja2
server {
    listen 80;
    location / {
        proxy_pass http://{{ web_backend_host }}:{{ web_backend_port }};
    }
}
```

Jinja expressions use `{{ ... }}`. Control structures use `{% ... %}`:

```jinja2
{% for package in application_packages %}
- {{ package }}
{% endfor %}
```

Filters transform values:

```jinja2
{{ optional_value | default('safe-default') }}
{{ database_password | quote }}
{{ application_service_name | to_json }}
```

Templates are helpful for Nginx configuration, systemd unit files, HTML, and
the app's database environment settings. Never put a real secret directly in
a template's source.

## 14. Handlers

A handler is a task that runs only when a changed task notifies it. This is
useful when a configuration change requires a service reload or restart:

```yaml
- name: Install Nginx config
  ansible.builtin.template:
    src: nginx.conf.j2
    dest: /etc/nginx/conf.d/lab.conf
  notify: Reload Nginx
```

Handlers normally run once at the end of the play, even if several tasks
notify them. If a service action must happen before later tasks, use
`ansible.builtin.meta: flush_handlers` deliberately. The application role
flushes its handler after rendering the service files so systemd can load and
start the new unit.

In this Ansible 2.20 lab, role handlers were resolved with role-qualified
notifications, for example `notify: "web : Reload Nginx"`. The handler's
declared name remains `Reload Nginx`.

## 15. Loops, conditions, and filters

Use `loop` when one task should apply to several values:

```yaml
- name: Create lab directories
  ansible.builtin.file:
    path: "/tmp/{{ item }}"
    state: directory
  loop:
    - web
    - app
    - database
```

Use `when` to run a task only when a condition is true:

```yaml
- name: Install the Debian-family web package
  ansible.builtin.apt:
    name: nginx
    state: present
  when: ansible_facts.os_family == "Debian"
```

Filters can provide defaults, transform strings or lists, and format output.
For example, `| default(8000)` supplies a fallback and `| quote` safely quotes
a value for a target format. A filter changes a value; it does not run a task.

## 16. Imports and includes (next to practise)

These features split larger automation into smaller files or roles:

- `import_tasks` and `import_role` are static: Ansible expands them while
  loading the playbook.
- `include_tasks` and `include_role` are dynamic: Ansible loads them while the
  play is running. This is useful when the included file depends on a loop or
  a runtime condition.
- `import_playbook` composes playbooks and is used at the top level, not as a
  normal task.

Short example:

```yaml
- name: Load tasks for this operating system
  ansible.builtin.include_tasks: "{{ ansible_facts.os_family }}.yml"
```

Start with direct tasks in a role. Split files when that improves readability.

## 17. Delegation and `run_once` (next to practise)

`delegate_to` runs a task on a different host from the play's current target.
For example, a check can run on the control host:

```yaml
- name: Check an endpoint from the control node
  ansible.builtin.uri:
    url: http://example.invalid/health
  delegate_to: localhost
```

`run_once: true` runs a task once rather than once per host:

```yaml
- name: Print a deployment message once
  ansible.builtin.debug:
    msg: "Starting deployment"
  run_once: true
```

Use these carefully: the chosen execution host matters. With `serial`, a
`run_once` task can run once per batch, so check the intended semantics.

## 18. Deployment strategies (next to practise)

The default `linear` strategy runs each task across the current batch of hosts
before moving to the next task. The `free` strategy lets each host proceed
through tasks as soon as it is ready:

```yaml
- hosts: app
  strategy: free
  tasks:
    - name: Ensure the app package exists
      ansible.builtin.apt:
        name: python3-flask
        state: present
```

`serial` limits how many hosts are updated at once:

```yaml
- hosts: web
  serial: 1
```

`forks` in Ansible configuration controls the maximum parallel hosts for
normal strategies. Choose rollout speed based on availability and risk, not
just convenience.

## 19. Privilege escalation

`become: true` runs tasks with elevated privileges. `become_user` selects a
different target account:

```yaml
- name: Create a PostgreSQL role
  community.postgresql.postgresql_user:
    name: ansible_app
    state: present
  become: true
  become_user: postgres
```

Ansible still connects over SSH as the inventory user. It then uses sudo (or
another configured escalation method). ACL support can be needed when
becoming an unprivileged user so temporary module files remain readable.
Never put become passwords in playbooks or inventory.

## 20. Ansible Vault and secret handling

Vault encrypts variable files so secrets are not stored as readable YAML:

```bash
ansible-vault create inventory/group_vars/database/vault.yml
ansible-vault edit inventory/group_vars/database/vault.yml
ansible-vault view inventory/group_vars/database/vault.yml
```

The file contains a variable such as:

```yaml
vault_postgresql_password: "<set-your-secret-locally>"
```

Run a playbook that uses the encrypted variable with:

```bash
ansible-playbook --ask-vault-pass playbooks/deploy-three-tier.yml
```

Keep the Vault password separate and private; never paste it into chat or
commit a Vault password file. Use `no_log: true` on tasks that handle secrets
so Ansible does not print their arguments or results. The lab also writes the
app's environment file with restrictive permissions.

Vault encryption protects a file at rest, not a running process. A task or
service that needs the secret must be able to access it at runtime.

## 21. Errors, checks, and testing

Check YAML and playbook structure before deployment:

```bash
ansible-playbook --syntax-check playbooks/deploy-three-tier.yml
ansible-playbook --list-hosts playbooks/deploy-three-tier.yml
ansible-playbook --list-tasks playbooks/deploy-three-tier.yml
```

`--check` previews many changes without applying them; `--diff` shows
rendered file changes. They are useful but not perfect for every module:

```bash
ansible-playbook --check --diff playbooks/deploy-three-tier.yml
```

Use `failed_when` to define a nonstandard failure condition and `changed_when`
to describe whether a command changed state. `block`, `rescue`, and `always`
can organize recovery, but do not hide failures or report success after an
operation failed.

Validate the actual outcome too. This lab checks Nginx syntax with `nginx -t`,
uses `uri` for HTTP responses, verifies that app1 can reach database port
5432, and queries PostgreSQL with `SELECT 1` from the app's health endpoint.

## 22. Custom modules, plugins, and collections (next to practise)

These are advanced extension points. Learn them after you can confidently
write and test roles.

### Custom Python module

A module is a small program that Ansible executes to manage one resource. It
should accept typed arguments, check current state, make only necessary
changes, and return structured output:

```python
from ansible.module_utils.basic import AnsibleModule

def main():
    module = AnsibleModule(argument_spec={"name": {"type": "str", "required": True}})
    module.exit_json(changed=False, name=module.params["name"])

if __name__ == "__main__":
    main()
```

Real modules must handle errors, check mode, and idempotency; this tiny example
only shows the basic shape.

### Plugins

Plugins extend Ansible at different points:

- **Callback:** formats or records task events and output.
- **Action:** runs part of a task on the controller before/while invoking a
  remote module.
- **Cache:** stores gathered facts or other cached data.
- **Inventory:** loads hosts from a source other than a static INI/YAML file.
- **Filter:** adds Jinja filters for transforming values.
- **Connection:** implements how Ansible connects to a managed host.

Use an existing plugin before writing a custom one; plugins affect the
automation engine and need focused tests.

### Collections

A collection is a versioned package of Ansible content: modules, plugins,
roles, and related files. Fully qualified names identify their namespace:

```yaml
community.postgresql.postgresql_db:
  name: ansible_lab
  state: present
```

This lab declares `community.postgresql` in `requirements.yml` and installs
it with:

```bash
ansible-galaxy collection install -r requirements.yml
```

Creating and publishing a custom collection is a later learning exercise.
Start a personal collection with:

```bash
ansible-galaxy collection init my_namespace.my_collection
```

The generated collection separates modules and plugins under `plugins/` and
can also contain roles, documentation, and tests.

## 23. Troubleshooting habits

Work from the nearest failing layer outward:

1. Check inventory resolution with `ansible-inventory --graph`.
2. Check SSH and Python execution with `ansible all -m ping`.
3. Read the failed task and exact module error before changing files.
4. Check service state with `systemctl status SERVICE --no-pager`.
5. Read recent service logs with `journalctl -u SERVICE -n 40 --no-pager`.
6. Check listeners and network paths separately from application login.
7. Validate configuration before reloading a service.

For example, a refused TCP connection means no service accepted the connection
or a firewall rejected it. A systemd `203/EXEC` error means systemd could not
execute the configured program path. Those are different problems and should
be diagnosed separately.

Do not respond to a date-related APT error by disabling repository date
checks; compare and correct the host clocks instead. Do not solve an unknown
error by printing passwords or weakening file permissions.

## 24. What the capstone taught us

The three-tier deployment connects the ideas:

1. **Inventory** names each VM and provides SSH connection details.
2. **Group variables** keep tier configuration separate from tasks.
3. **Roles** divide the work into database, application, and web
   responsibilities.
4. **Modules** install packages, create users/files, configure services, and
   manage PostgreSQL declaratively.
5. **Templates** create the Flask app, environment file, systemd unit, and
   Nginx configuration from variables.
6. **Handlers** restart or reload services only when relevant files change.
7. **Vault** keeps the database password encrypted and out of task output.
8. **Validation** checks the real route from Nginx through Flask to PostgreSQL.
9. **Idempotency** means a repeat deployment reports `changed=0`.

The next step in learning is to practise the advanced topics above in small
labs, one at a time, before adding more complexity to the capstone.
