# GLOBIOM FADN module

FADN layer for IIASA GLOBIOM.

## Purpose

This repository turns EU Farm Accountancy Data Network (FADN) farm-level accounting data into per-hectare production costs for the GLOBIOM agricultural model — broken down by crop, production system (subsistence, low-input, high-input, irrigated) and NUTS2 region.

## How it works, in brief

FADN reports costs at the farm level, not per crop, so the pipeline imports and cleans the raw FADN data, then statistically allocates each farm's costs down to the individual crops it grows, aggregates and maps the results onto GLOBIOM's own crop/region/production-system classification, and validates the outcome against an independent benchmark.

For the full methodology, data preparation steps, model specification, configuration reference, and installation instructions, see [`TECHNICAL_NOTE.md`](TECHNICAL_NOTE.md).


## Installation

### Prerequisites

- Windows, with [R](https://cran.r-project.org/) (developed against 4.5.x) and [GAMS](https://www.gams.com/) installed locally.
- Git, and access to this repository (see below).

The code can be installed anywhere — all paths are configurable via `install.bat`/`config.ini` (see below). It's recommended, though, to keep a single parent folder with `code\`, `database\`, and `external_data\` as siblings inside it, e.g.:

```text
<your_parent_folder>\
  code\           ← this repository
  database\       ← generated outputs and config.ini (not in git)
  external_data\  ← IIASA-provided reference data (not in git)
```

The rest of this guide uses `E:\iiasa_fadn\` as an example parent folder — substitute your own location throughout. (If you'd like `E:` specifically to point somewhere else, e.g. a network share, see Annex G of [`TECHNICAL_NOTE.md`](TECHNICAL_NOTE.md) for how to map a drive letter to a folder.)

### 1. Get access to the repository

This is a **private** GitHub repository (`dkremmydas/iiasa_fadn`). Cloning it requires a GitHub account that has been explicitly granted access as a collaborator.

- If you don't have access yet, ask the repository owner ([dkremmydas](https://github.com/dkremmydas)) to add your GitHub username as a collaborator.
- Once you've accepted the invite, authenticate before cloning — either:
  - **HTTPS**, using a [personal access token](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens) in place of your password (GitHub no longer accepts plain passwords over HTTPS), or
  - **SSH**, using an [SSH key added to your GitHub account](https://docs.github.com/en/authentication/connecting-to-github-with-ssh).

### 2. Clone the repository

Clone it into `E:\iiasa_fadn\code`:

```bat
git clone https://github.com/dkremmydas/iiasa_fadn.git E:\iiasa_fadn\code
```

(or, over SSH: `git clone git@github.com:dkremmydas/iiasa_fadn.git E:\iiasa_fadn\code`)

If cloning fails with a permission/authentication error, it almost always means access hasn't been granted yet, or the token/SSH key isn't set up correctly — see step 1.

### 3. Add the external data

The `external_data\` folder (raw FADN reference/validation data provided by IIASA) is **not** part of this git repository. Request it separately and copy it into `E:\iiasa_fadn\external_data`. See Annex F.3 of [`TECHNICAL_NOTE.md`](TECHNICAL_NOTE.md) for what it should contain.

### 4. Run the installer

From `E:\iiasa_fadn\code`, run:

```bat
install.bat
```

This prompts for the relevant paths (code/database/external-data directories, the raw FADN CSV location, `Rscript.exe`, and the GAMS executable), installs the required CRAN R packages, and generates `E:\iiasa_fadn\database\config.ini`, which all pipeline scripts depend on.

**Tip:** it helps with data management to set a system environment variable `IIASA_FADN_DATABASE_DIR` pointing to your database directory (e.g. `E:\iiasa_fadn\database`). Every script picks it up automatically, so you won't need to pass `database_dir="..."` on the command line each time you run a step — this is especially handy if you keep multiple checkouts of the code pointing at the same database, or move the database directory around. On Windows: **System Properties → Environment Variables → New...** (under System variables, so it applies regardless of which shell/IDE launches R).

### 5. Download the `libraries` and `docs` folders from the release

The [v1.0 release](https://github.com/dkremmydas/iiasa_fadn/releases/tag/v1.0) has two additional folders attached as assets that are not part of the git repository itself:

- **`libraries`** — package archives for the R packages that are not on CRAN and are **not** installed by `install.bat` (e.g. `ifmcapRtools`, the custom IIASA FADN utility package).
- **`docs`** — supporting documentation.

To install them:

1. Go to the [v1.0 release page](https://github.com/dkremmydas/iiasa_fadn/releases/tag/v1.0) and download the `libraries` and `docs` assets.
2. Extract them locally, e.g. `E:\iiasa_fadn\libraries` and `E:\iiasa_fadn\docs`.
3. Install the R packages from the local `libraries` files, e.g. in R:

   ```r
   install.packages(
     list.files("E:/iiasa_fadn/libraries", full.names = TRUE),
     repos = NULL, type = "source"
   )
   ```

For the full step-by-step procedure (including how to map a drive letter to a non-`E:` location) and the complete configuration reference, see Annex G of [`TECHNICAL_NOTE.md`](TECHNICAL_NOTE.md).

## Usage

- `run_all.bat` — runs the full pipeline in sequence
- Individual steps can also be run directly through Rscript or RStudio
