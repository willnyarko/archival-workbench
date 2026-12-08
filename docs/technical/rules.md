# Validation codes

These codes identify the file problems that the label engine in Archival Workbench reports. The table is a copy of the code list in the Label Generator project's `docs/technical/rules.md`, limited to the codes in `label_generator/config/content.toml`. Each code keeps its meaning, and a retired code is never reused.

| Code | Condition |
| --- | --- |
| `VAL-PRE-001` | There is no file at the path, or the path is not a file. |
| `VAL-PRE-002` | The input type is unsupported: only `.xml` and `.csv` are accepted. |
| `VAL-PRE-003` | The input file exists but cannot be read. |
| `VAL-PRE-005` | The input file is empty. |
| `VAL-STR-001` | An `.xml` file cannot be read as EAD: it is not EAD, the XML is malformed, the namespace is neither EAD2002 nor EAD3, or there is no `archdesc`. |
| `VAL-SEM-001` | No labelable box or folder rows were derived from the input. |
