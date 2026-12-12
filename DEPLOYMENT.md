# Deploying BFTS (Project Track PH) on Railway

Budget and Financial Tracking System: Spring Boot 3.2.5, Java 17, Thymeleaf, MySQL.

This guide covers the files that were added to make the project Railway-ready, the exact steps to deploy, how to verify the app, and what to do when something goes wrong.

> **Status note for the team:** fill in the "Deployment record" table at the bottom once you have deployed (URL, date, who did it). Everything else in this guide is the repeatable procedure.

---

## 1. What was changed to make the project deployable

| File | Change | Why |
|---|---|---|
| `Dockerfile` (new) | Two-stage build: Maven 3.9 + JDK 17 builds the jar with `-DskipTests`, then a slim JRE 17 image runs it | Railway builds and runs this image. Tests are skipped because `BftsApplicationTests` needs a live MySQL database, which does not exist during the build |
| `railway.json` (new) | Selects the Dockerfile builder, health check on `/login`, restart on failure | Railway only marks a deploy healthy once `/login` returns HTTP 200 |
| `.dockerignore` (new) | Excludes `target/`, `.git`, logs, `docs/` | Smaller, faster builds |
| `application.properties` | Port, database URL, user and password now read from environment variables, with the old XAMPP values as defaults. SQL logging off, Thymeleaf cache on, connection pool limited to 5 | Railway assigns the port at runtime and provides database credentials as variables. Local XAMPP development still works with no changes |
| `TransactionController.java` | Fixed a budget bug when editing an **expense that stays in the same project** (see section 6) | Before the fix, the old amount was not returned to the remaining balance, so balances drifted after edits |
| Templates and CSS | Used the newer copy found in the nested `Budget-And-Finance-Tracking-System-master/` folder (themed UI with `static/css/app-theme.css` and the shared sidebar fragment). The older duplicate folder tree and the `hs_err_pid11196.log` crash dump were removed | The zip contained two copies of the project. The Java code was identical, only the templates differed, and every newer template references the theme CSS and sidebar fragment |
| `mvnw`, `.java` files | Line endings normalised to LF | CRLF in a shell script breaks it on Linux |
| `docs/sample-data-dump.sql` | The original MySQL dump, kept for reference only | Not needed for deployment (see step 7) |

No database schema script is required. Hibernate (`ddl-auto=update`) creates all tables on first start, and `BftsApplication` seeds the three default roles and users.

---

## 2. Prerequisites

- A GitHub account with this project pushed to a repository
- A Railway account (https://railway.com), signed in with GitHub
- Railway plan with enough memory for a JVM: allow at least 512 MB for the app service

---

## 3. Deployment steps

### Step 1: Push the project to GitHub

From the project root (the folder containing `pom.xml` and `Dockerfile`):

```bash
git init
git add .
git commit -m "BFTS: Railway-ready"
git branch -M main
git remote add origin https://github.com/<your-user>/<your-repo>.git
git push -u origin main
```

The `Dockerfile` and `pom.xml` must be at the **repository root**, not in a subfolder. If you put the project in a subfolder, set **Settings → Source → Root Directory** in Railway to that folder.

### Step 2: Create the Railway project and the database

1. Railway dashboard → **New Project** → **Provision MySQL** (or **Empty Project** → **+ New** → **Database** → **Add MySQL**).
2. Wait until the MySQL service shows as active. Keep its default name, `MySQL`; the variable references below depend on that name.

### Step 3: Add the app from GitHub

1. In the same project: **+ New** → **GitHub Repo** → select your repository.
2. Railway detects `railway.json` and builds with the Dockerfile. The first build takes a few minutes (Maven downloads dependencies). It may fail or crash-loop on its first deploy because the database variables are not set yet. That is expected; continue to step 4.

### Step 4: Connect the app to MySQL

Open the **app service → Variables → Raw Editor** and paste:

```
MYSQLHOST=${{MySQL.MYSQLHOST}}
MYSQLPORT=${{MySQL.MYSQLPORT}}
MYSQLDATABASE=${{MySQL.MYSQLDATABASE}}
MYSQLUSER=${{MySQL.MYSQLUSER}}
MYSQLPASSWORD=${{MySQL.MYSQLPASSWORD}}
```

Use the service's real name if you renamed it (`${{<name>.MYSQLHOST}}`). These references use Railway's private network (`*.railway.internal`), so the database is not exposed to the internet and traffic is free.

Do **not** set `PORT`. Railway sets it, and the app reads it.

Optional variables:

| Variable | Default | Purpose |
|---|---|---|
| `DDL_AUTO` | `update` | Set to `validate` once the schema is stable if you want Hibernate to stop altering tables |
| `SHOW_SQL` | `false` | `true` prints SQL in the logs for debugging |
| `DB_POOL_SIZE` | `5` | Database connection pool size |
| `SPRING_DATASOURCE_URL` | built from the variables above | Full JDBC URL override |

Saving variables triggers a redeploy.

### Step 5: Generate a public URL

App service → **Settings → Networking → Generate Domain**. If Railway asks for a port, use the value of the `PORT` variable shown in the service (the app listens on whatever Railway provides).

### Step 6: Confirm the deploy is healthy

1. **Deployments → View logs.** A good start ends with lines similar to:
   ```
   Started BftsApplication in ... seconds
   BFTS DEFAULT USERS INITIALIZED
   ```
2. The deployment turns **Active** once `/login` passes the health check.
3. Open `https://<your-domain>.up.railway.app/` and you should see the login page.

### Step 7 (optional): Load the sample data

Skip this for a clean system. The dump in `docs/sample-data-dump.sql` contains test records (for example a payment dated 2003 and one for ₱23), and it **drops and recreates** the tables, so only run it on an empty or disposable database.

```bash
# Use the MySQL service's public connection details (MySQL service → Connect → Public Network)
mysql -h <public-host> -P <public-port> -u root -p railway < docs/sample-data-dump.sql
```

After importing, restart the app service once.

---

## 4. Default accounts

Created automatically on first start:

| Role | Username | Password |
|---|---|---|
| Administrator | `admin` | `admin123` |
| Project Manager | `manager` | `manager123` |
| Finance Officer | `finance` | `finance123` |

These credentials are public in the source code. See section 7 before sharing the URL widely.

---

## 5. Verification checklist (smoke test)

Run through this on the live URL after every deployment:

- [ ] `/` shows the login page with styling (CSS loaded)
- [ ] Wrong password shows "Invalid username or password."
- [ ] Log in as `admin`, `manager` and `finance`; each lands on the dashboard
- [ ] Visiting `/dashboard` in a private window (logged out) redirects to `/login`
- [ ] **Projects:** create a project with code `TEST-001` and budget `100000`; duplicate code is rejected
- [ ] **Transactions:** add an `EXPENSE` of `10000` and the project's remaining balance on the dashboard drops to `90000`
- [ ] **Transactions:** an expense larger than the remaining balance is rejected
- [ ] **Transactions:** edit that expense to `15000` (same project); remaining balance becomes `85000` (this is the case fixed in section 6; it must not show 75000)
- [ ] **Transactions:** delete the expense; remaining balance returns to `100000`
- [ ] **Payments:** add, edit, filter and delete a payment
- [ ] **Reports:** page loads and the CSV export downloads
- [ ] Redeploy once and confirm data is still there (the database is a separate service, so it persists)

---

## 6. Bug fixed during preparation

**Symptom:** editing an existing expense without changing its project left the project's remaining balance wrong. Example: budget 100,000 and an expense of 10,000 (remaining 90,000). Editing the expense to 15,000 should give 85,000, but the old code produced 75,000, because the old 10,000 was never given back.

**Cause:** `updateTransaction` loaded the same budget row twice (`oldBudget` and `newBudget`). Each repository call runs in its own transaction, so the two objects were independent. The restored balance was saved first, then the stale copy was saved over it.

**Fix:** when the old and new project are the same, the deduction is applied to the copy that already has the old amount restored.

---

## 7. Recommended hardening (not done, needs team decision)

These are limitations of the application itself, not of Railway:

1. **Passwords are stored and compared in plain text**, and the default passwords are in `BftsApplication.java`. Change the three default passwords after first login, or add Spring Security with BCrypt.
2. **Roles are not enforced.** Any logged-in user can open every page (the code only checks that a session exists). The role is displayed but not used for authorization.
3. **No CSRF protection** on the POST forms.
4. `/logout` is a GET request.

For a school demo these are usually acceptable if the URL is not widely shared. For anything real, address 1 and 2 first.

---

## 8. Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Build fails at `mvn package` | Compile error or Maven could not download dependencies | Open the build log, read the first `ERROR` line, and redeploy |
| `Communications link failure` / `Connection refused` in logs | `MYSQL*` variables missing or MySQL service not ready | Re-check step 4 spelling and the service name; redeploy after MySQL is Active |
| `Access denied for user` | Wrong or stale `MYSQLPASSWORD` | Use the `${{MySQL.MYSQLPASSWORD}}` reference rather than a copied value |
| `Public Key Retrieval is not allowed` | JDBC URL overridden without the flag | Keep `allowPublicKeyRetrieval=true` in `SPRING_DATASOURCE_URL` |
| Health check fails, deploy never goes Active | App crashed on startup or runs out of memory | Read the deploy logs; confirm the service has at least 512 MB |
| `Killed` / `OutOfMemoryError` in logs | Memory limit too low | Raise the service memory limit; `JAVA_TOOL_OPTIONS` already caps the heap to 70% of the container |
| Page loads without styling | Static files missing from the jar | Confirm `src/main/resources/static/css/app-theme.css` is committed to Git |
| `Table 'bfts_db.users' doesn't exist` | `DDL_AUTO` set to `validate`/`none` on an empty database | Unset `DDL_AUTO` (or set `update`) for the first start |
| Logged out unexpectedly after a redeploy | Sessions are stored in memory | Expected; log in again |

---

## 9. Updating the app

Push to `main`. Railway rebuilds and redeploys automatically, and the database is untouched. Schema changes to entity classes are applied by Hibernate on startup (`ddl-auto=update` adds columns and tables but never drops them).

---

## 10. Deployment record

| Item | Value |
|---|---|
| Public URL | |
| Date deployed | |
| Deployed by | |
| Railway project name | |
| Git commit deployed | |
| Smoke test (section 5) passed on | |
