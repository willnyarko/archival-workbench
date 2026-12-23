# Archival Workbench

I built Archival Workbench for the archives assistants and archivists who prepare description for ArchivesSpace at Yale. It brings three kinds of work into one window: Yale Custom 2.0 spreadsheets, ArchivesSpace native spreadsheets, and container labels. You open a source once, choose an action, and review the results in the window before deciding what to keep. Your files stay on your computer, and the import into ArchivesSpace is always done by hand, in ArchivesSpace.

## Using the application

### Opening it

Install **Archival Workbench 0.3.0** manually once to receive future updates in the app. If you have an older copy, save your results, close Workbench and keep that copy in a separate folder until the new one works.

Use the download your unit provides or go to [Archival Workbench releases](https://github.com/willnyarko/archival-workbench/releases). For **v0.3.0**, choose one ZIP under **Assets**. Skip `latest.json` and the source code archives. Extract the ZIP into a folder where you can save files.

| Computer | Download | How to open it |
| --- | --- | --- |
| Windows x64 | `Archival-Workbench-windows-x64.zip` | Choose **Extract All**. Open the extracted `Archival Workbench` folder and double-click `Archival Workbench.exe`. Keep the `resources` folder beside the EXE. |
| Mac with Apple silicon | `Archival-Workbench-mac-arm64.zip` | Extract the ZIP in Finder and open `Archival Workbench.app`. |
| Mac with Intel processor | `Archival-Workbench-mac-x64.zip` | Extract the ZIP in Finder and open `Archival Workbench.app`. |

On Windows, look for an x64 processor under **Settings > System > About > System type**. On a Mac, open the Apple menu and choose [About This Mac](https://support.apple.com/en-us/116943). Look for **Chip** (Apple silicon) or **Processor** (Intel).

Windows requires Microsoft Edge WebView2 and .NET Framework. Workbench includes Python, Java, the XML processors and the label tools. You can run it without installing oXygen or standalone Label Generator.

**If a security warning appears or the app is blocked**, stop and contact IT. Windows may flag an unknown publisher. The Mac app is unnotarized. Report the file name, operating system and warning text without collection details. Leave security settings in place.

Look for **Version 0.3.0** and **Check for updates** at the bottom of the window. Keep the extracted app in place and open it with the same shortcut or launcher each time.

### What you can open

Any Yale Custom 2.0 or ArchivesSpace native spreadsheet, or any EAD, can be checked, turned into a PDF or draft MARCXML, and used to make labels. Beyond that:

| Source | Also available |
| --- | --- |
| Yale Custom 2.0 CSV | A hierarchy preview, and **Prepare for ArchivesSpace**, which generates import EAD2002, checks it against the schema and Schematron, previews its actual hierarchy, and adds the review PDF, findings, original CSV and import instructions. |
| ArchivesSpace native CSV or XLSX | Preparation keeps your original importer file, ready for **Load via Spreadsheet** on an existing Resource. Workbooks may keep their introductory rows on the Data sheet. |
| EAD2002 or EAD3 | Choose the spreadsheet format first, then make a CSV in that format. Yale Custom 2.0 also offers a finding aid tree, and making a spreadsheet from an EAD keeps the original XML with the results. If the export lacks a Resource URI, you can enter one for an ArchivesSpace native spreadsheet. For EAD2002, **Validate against schema** tests it against the EAD2002 schema and Schematron. |
| MARCXML | **Validate against schema** tests it against the MARC21 schema. The findings and a report of the rules that applied can be saved. |
| Label Generator spreadsheet | Labels only: an older or reduced spreadsheet that only the label engine reads. |

### Working from results

**Use as source** turns a generated EAD, spreadsheet or MARCXML record into the source for the next action; earlier results remain available. In either workflow, MARCXML made from an EAD needs the collection title and call number. When the EAD prepared for ArchivesSpace is used as the source for a MARCXML output, the placeholder values that were supplied by the prep, such as the collection date, extent and language, are left out. However, the values you entered remain: this includes a deliberate zero extent or the language code `und`.

### Spreadsheet templates

**Spreadsheet templates** has the current Yale starter sheet and column catalog, and the native CSV and XLSX.

### Completing collection identity

If a Yale Custom CSV is missing its collection title or call number, choose **Complete collection identity**, then **Create corrected sheet**. Save the copy, choose **Use as source** on it, then **Generate EAD for ArchivesSpace import**. For any other change to the cells, edit the saved sheet in your spreadsheet program and open it again.

### Labels

Choose folders, boxes or both, for the whole collection, particular boxes, or top-level groups. Numbering, first folder, layout, label stock, collection identity, and folder lists on box labels are all adjustable.

On labels, `Notes for <title>Workshop</title>` prints as “Notes for Workshop”. If a marked title is blank or malformed, the full field stays visible for review. The source spreadsheet stays unchanged.

**Folder details on box labels** defaults to **Omit**. Choose **Folder numbers or ranges** for “Folders 1–8” or **Folder count** for “8 folders”. The choice applies to previews, printed boxes and box rows. It leaves folder labels and numbering unchanged. Standard Avery 5164 proofs and Word sheets use 10-point Arial with extra space after the repository and before the box number.

**Note 305** flags a numbered folder on a parent description when no folder row matches that box and folder. Open the note beside **Print these sheets** or read it with the results of **Generate labels**. Compare the entries with the physical folders before printing. The note leaves the sheets and numbering unchanged.

- **Preview sheets** shows the layout you asked for.
- **Print these sheets** opens a print window. Turn off headers, footers and automatic scaling.
- **Generate labels** writes the selected Word sheets, CSV rows, HTML proofs and Excel workbooks. The Excel and CSV files contain the label data, row by row.

Print a test page on plain US Letter paper at **Actual size (100%)** with **Fit to page** off. Hold it against the matching Avery sheet and compare both columns at the top and bottom. Check that long titles and their dates fit before you load label stock.

### Saving

You can save a single run or the whole session, and every save goes into a new folder. When preparation stops, its findings appear in the window and the import file is withheld. Your source files remain as they were. Save the results you need before you close the window.

## Desktop updates

Workbench checks [GitHub Releases](https://github.com/willnyarko/archival-workbench/releases) when you open it. To check again, choose **Check for updates** at the bottom of the window. You can keep working offline. Update checks send no collection files or label data.

1. Read the changes. To keep working, choose **Remind me later**.
2. Before updating, save any results you need and close the print window. Choose **Install and restart** and confirm if asked. Workbench verifies the signed update information and checks the download.
3. The new session starts with no files open. Check the version at the bottom of the window. If the update fails to start, the previous working version reopens.

Each update includes both spreadsheet workflows and the label tools inside Workbench. Standalone Label Generator updates separately.

See [Releasing Archival Workbench](RELEASING.md) for building, testing and signing. Local builds without a public key skip network checks.

## How it is maintained

The window calls a local Python workflow directly. The two maintained spreadsheet routes are in `routes/`, and the build includes their executable XSLT, schemas, vocabularies, fonts and templates. The label engine, with its readers, selection rules, layout settings and writers, is in `label_generator/`; `label_generator/cli_core/` is a copy of the command-line engine from my Label Generator project.

| File | Role |
| --- | --- |
| `workflow.py` | Source intake, transformation arguments, label generation, and assembly of the review and import files |
| `bridge.py` | Native file dialogs, previews and saving. Each action writes into its own private folder, and a save appears in its destination only once complete. |
| `index.html`, `ui.js`, `style.css` | The window, a native webview in which the file and PDF previews also run |
| `build.py` | Selection of the production dependencies. Each build records hashes of the application, route resources and processors in `build.json`, and ships the Python dependency lock. |

Run the commands below from the `archival-workbench` folder.

The [label tests](tests/test_typography.py) check how changes to the folder and box label settings come through in the Word sheets and HTML proofs. To try a typography change, edit `label_generator/cli_core/config/typography.toml`, rebuild, and run:

```sh
uv run --python 3.12 --no-project --with-requirements requirements.lock --with pytest python -m pytest tests/test_typography.py
```

## Building

You need Python 3.12 and uv, and for the target platform:

- an extracted **python-build-standalone CPython 3.12** (the local builds used 3.12.13; on Windows it also includes the pip distlib GUI launcher)
- a relocatable Java runtime with the `java.desktop` and `java.xml` modules, for font and XML processing
- a folder with **Saxon-HE 12.5** and its resolver jars
- the **Apache FOP 2.11** distribution folder, with its `build/` and `lib/`

The processor distributions can be used as they are. Pass their paths and the target's Python and Java runtimes to the build, which uses the routes and label sources in this folder by default:

```sh
python3 build.py --target mac-arm64 --output dist/mac-arm64 \
  --python-home "$TARGET_PYTHON" --java-home "$TARGET_JRE" \
  --saxon-dir "$SAXON_JARS" --fop-dir "$FOP_DISTRIBUTION"
```

The other targets are `mac-x64` and `windows-x64`. Build into a fresh folder each time, and copy or zip the entire application that results. The application uses only its own packaged runtimes, whatever Java or Python the computer already has.
