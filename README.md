# kdeps packages

The files that `kdeps install` downloads and that [kdeps.io](https://kdeps.io) lists: ready-made agents, agencies and components for [kdeps](https://github.com/kdeps/kdeps), and the assets of kdeps itself.

You do not need to clone this repository to use a package. Install it by name (see [Use a package](#use-a-package)). The formulas that give each package its name are in [kdeps/registry](https://github.com/kdeps/registry).

## What is in each folder

| Folder | Contents |
| :--- | :--- |
| `agencies/<name>/` | An agency: its source, and one `<version>.kagency` archive for each release |
| `workflows/<name>/` | A workflow (an agent): its source, and one `<version>.kdeps` archive for each release |
| `components/<name>/` | A component (a step that any workflow can call): its source, and one `<version>.komponent` archive for each release |
| `examples/<name>/` | The [ready-made examples](https://kdeps.io/examples): one `<version>.tar.gz` archive and one `<version>.md` README for each release. Their source is in [`examples/` of kdeps/kdeps](https://github.com/kdeps/kdeps/tree/main/examples). CI of kdeps/kdeps writes them: do not change them by hand |
| `assets/`, `resources/` | The assets and resource pages of kdeps itself. CI of kdeps/kdeps writes them: do not change them by hand |

## Use a package

```bash
kdeps install frontdesk-agency      # the release that the registry names
kdeps run frontdesk-agency --dev    # run it from any folder; --dev makes an API token
kdeps list                          # show what is installed
```

A component is not run: it is a step for your own workflow. Install it in the folder of the workflow, and call it by name.

```bash
kdeps install prioritize            # into components/prioritize
kdeps info prioritize               # its inputs
```

Each agent and agency has its own web interface on the port of its API. `kdeps run`
prints the address, such as `http://127.0.0.1:17200/`: open it for a form for each route,
examples that you load in one click, and next to each result the API request and
response. It asks once for the API token, which
`kdeps config --token` prints. Without `--dev`, set a token of your own in
`KDEPS_API_AUTH_TOKEN` first.

If kdeps finds no package with that name, run `kdeps upgrade --check`, then install again. The README in the folder of a package tells you what it does and what it needs.

To read or change one, open its folder: the YAML files there are the source of the newest release.

```bash
kdeps validate agencies/frontdesk-agency
kdeps test agencies/frontdesk-agency
```

## Release a package

1. Change the source in its folder, and raise `metadata.version` (and `version` in `kdeps.pkg.yaml`).
2. Run `kdeps validate`, `kdeps test` and `kdeps verify` on the folder.
3. Run `kdeps build --to package <folder>`, and save the archive in the folder as `<version>.kagency`, `<version>.kdeps` or `<version>.komponent`. Keep the older archives: an install can name an older version.
   The archive can have 1 MB at most: a `.kdepsignore` file with the line `screenshots/` leaves the pictures out. The README shows them from here.
   A package with an API also has `public/index.html` (the web interface, the same file in
   every package: copy it from another package) and `public/app.json` (the routes, the fields
   and the examples of this package), and this in `deploy:` of the workflow that has `apiServer`:

   ```yaml
   webServer:
     routes:
       - path: /
         serverType: static
         publicPath: ./public
   ```
4. Open a pull request. CI runs [`check_packages.py`](.github/scripts/check_packages.py) (the archive is a build of the folder, no published file changed, each checksum is right), the tests of each package with the released kdeps, and an accessibility check of each web interface. To run them on your computer:

   ```bash
   python3 .github/scripts/check_packages.py --base origin/main
   (cd .github/a11y && npm ci && npx playwright install chromium && npm test)
   ```
5. After the merge here, run `kdeps publish` with the raw URL of the archive on `main`. Save its output as `formulas/<name>.yaml` in kdeps/registry, with `github: kdeps/packages` and `readme: <folder>/README.md`.

The [registry guide](https://kdeps.com/registry/) and the [formula specification](https://kdeps.com/reference/registry/formula-spec) on kdeps.com have the details.

## License and security

The packages are under the [Apache License 2.0](LICENSE). To report a security problem, read [SECURITY.md](SECURITY.md).
