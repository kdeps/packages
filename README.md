# kdeps packages

The files that [kdeps.io](https://kdeps.io) lists and that `kdeps install` downloads.
The formulas that name them are in [kdeps/registry](https://github.com/kdeps/registry).

| Folder | Contents |
| :--- | :--- |
| `agencies/<name>/` | An agency: its source, and one `<version>.kagency` archive for each release |
| `workflows/<name>/` | A workflow (an agent): its source, and one `<version>.kdeps` archive for each release |
| `assets/`, `resources/` | The assets and resource pages of kdeps itself. CI of kdeps/kdeps writes them: do not change them by hand |

## Use a package

```bash
kdeps install frontdesk-agency      # the release that the registry names
kdeps exec frontdesk-agency
```

To read or change one, open its folder: the YAML files there are the source of the newest release.

```bash
kdeps validate agencies/frontdesk-agency
kdeps test agencies/frontdesk-agency
```

## Release a package

1. Change the source in its folder, and raise `metadata.version` (and `version` in `kdeps.pkg.yaml`).
2. Run `kdeps validate`, `kdeps test` and `kdeps verify` on the folder.
3. Run `kdeps bundle package <folder>`, and save the archive in the folder as `<version>.kagency` or `<version>.kdeps`. Keep the older archives: an install can name an older version.
4. After the merge here, run `kdeps create` with the raw URL of the archive on `main`. Save its output as `formulas/<name>.yaml` in kdeps/registry, with `github: kdeps/packages` and `readme: <folder>/README.md`.
