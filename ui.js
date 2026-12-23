"use strict";
const el = (id) => document.getElementById(id);
const make = (tag, text) => {
  const node = document.createElement(tag);
  node.textContent = text;
  return node;
};
const button = (text, fn, style) => {
  const node = make("button", text);
  if (style) node.className = style;
  node.onclick = () => perform(fn);
  return node;
};
let source,
  busy = false;
const runs = [];
const api = () => window.pywebview.api;
const title = {
  validate: "Check against Yale and ArchivesSpace rules",
  prepare: "Prepare for ArchivesSpace",
  ead: "Generate EAD for ArchivesSpace import",
  identity: "Complete collection identity",
  tree: "Preview finding aid tree",
  flatten: "Generate spreadsheet from EAD",
  pdf: "Generate PDF",
  marc: "Generate MARCXML",
  formal: "Validate against schema",
  labels: "Make container labels",
};
const routes = {
  "yale-custom": "Yale Custom 2.0",
  "aspace-native": "ArchivesSpace native",
  ead: "EAD finding aid",
  labels: "Label Generator spreadsheet",
  marcxml: "MARCXML",
};
async function perform(action) {
  if (busy) return;
  busy = true;
  document.querySelector("main").inert = true;
  el("error").hidden = true;
  try {
    await action();
  } catch (err) {
    el("error").textContent = err.message || String(err);
    el("error").hidden = false;
    el("feedback").textContent = "";
  } finally {
    busy = false;
    document.querySelector("main").inert = false;
  }
}
function selectedRoute() {
  return source.kind === "ead" ? el("route").value : source.kind;
}
function accept(file) {
  if (!file) return;
  source = file;
  el("source-heading").textContent = file.name;
  el("source-info").textContent = routes[file.kind];
  el("choose").textContent = "Open another file…";
  el("workspace").hidden = false;
  el("route-wrap").hidden = file.kind !== "ead";
  if (["yale-custom", "aspace-native"].includes(file.kind))
    el("route").value = file.kind;
  el("feedback").textContent = "";
  actions();
}
function actions() {
  el("options").hidden = true;
  const route = selectedRoute();
  let keys;
  if (source.kind === "marcxml") keys = ["formal"];
  else if (source.kind === "labels") keys = ["labels"];
  else if (source.kind === "ead")
    keys = [
      "flatten",
      "validate",
      ...(route === "yale-custom" ? ["tree"] : []),
      "pdf",
      "marc",
      "labels",
    ];
  else
    keys = [
      "prepare",
      "validate",
      ...(route === "yale-custom" ? ["identity", "ead", "tree"] : []),
      "pdf",
      "marc",
      "labels",
    ];
  if (source.ead2002) keys.push("formal");
  el("operations").replaceChildren(
    ...keys.map((k, i) =>
      button(title[k], () => configure(k), i === 0 ? "primary" : ""),
    ),
  );
}
function field(parent, text, key, choices, value = "") {
  const label = make("label", text);
  const node = document.createElement(choices ? "select" : "input");
  node.name = key;
  if (choices) for (const [v, t] of choices) node.add(new Option(t, v));
  node.value = value;
  label.append(node);
  parent.append(label);
  return node;
}
function settings() {
  const options = {};
  for (const control of el("options").querySelectorAll(
    "input[name],select[name]",
  )) {
    if (!control.disabled && control.type !== "checkbox")
      options[control.name] = control.value;
  }
  options.formats = [
    ...el("options").querySelectorAll("input[type=checkbox]:checked"),
  ].map((n) => n.value);
  return options;
}
async function configure(key) {
  const panel = el("options");
  panel.replaceChildren(make("h3", title[key]));
  panel.hidden = false;
  if (key === "identity") {
    const current = await api().collection_identity();
    if (current.collection_name && current.call_number) {
      panel.append(make("p", "This sheet already supplies the collection title and call number."));
      return;
    }
    for (const [code, label] of [["collection_name", "Collection title"], ["call_number", "Call number"]]) {
      const input = field(panel, label, code, null, current[code]);
      input.readOnly = Boolean(current[code]);
    }
    panel.append(button("Create corrected sheet", () => execute(key, settings()), "primary"));
    return;
  }
  if (key === "labels") {
    await labelControls(panel);
    return;
  }
  if (key === "flatten" && selectedRoute() === "aspace-native") {
    const uri = field(
      panel,
      "Resource URI, if missing from the EAD",
      "resource_uri",
    );
    uri.placeholder = "/repositories/2/resources/123";
    panel.append(
      button(
        "Create native spreadsheet",
        () => execute(key, settings()),
        "primary",
      ),
    );
    return;
  }
  panel.hidden = true;
  await execute(key, {});
}
async function labelControls(panel) {
  const facts = make("p", "Reading label choices…");
  panel.append(facts);
  const types = field(
    panel,
    "Labels to generate",
    "labels",
    [
      ["both", "Folders and boxes"],
      ["folders", "Folders only"],
      ["boxes", "Boxes only"],
    ],
    "both",
  );
  const scope = field(
    panel,
    "Selection",
    "scope",
    [
      ["all", "Whole collection"],
      ["boxes", "Selected boxes"],
      ["aggregates", "Selected top-level groups"],
    ],
    "all",
  );
  const choices = field(panel, "Box indicators or group numbers", "choices");
  choices.placeholder = "1, 3-5";
  const options = make("details", "");
  options.append(make("summary", "Numbering, stock, and collection details"));
  panel.append(options);
  const numbering = field(options, "Folder numbering", "numbering", [
    ["", "Use source or per-box default"],
    ["non-continuous", "Restart in each box"],
    ["continuous", "Through the collection"],
  ]);
  const first = field(
    options,
    "First folder number",
    "first_folder",
    null,
    "1",
  );
  first.type = "number";
  first.min = "1";
  const layout = field(
    options,
    "Folder layout",
    "folder_layout",
    [
      ["regular", "Left and right labels"],
      ["left", "Left labels only"],
    ],
    "regular",
  );
  const box = field(
    options,
    "Box stock",
    "box_format",
    [
      ["auto", "Use container type"],
      ["default", "Full size"],
      ["half-hollinger", "Half-Hollinger"],
      ["flat", "Flat"],
    ],
    "auto",
  );
  const boxText = field(
    options,
    "Folder details on box labels",
    "box_folder_text",
    [
      ["omit", "Omit"],
      ["range", "Folder numbers or ranges (Folders 1–8)"],
      ["count", "Folder count (8 folders)"],
    ],
    "omit",
  );
  field(options, "Collection title override", "collection");
  field(options, "Call number override", "call_number");
  const repositories = await api().repository_choices();
  field(options, "Repository override", "repository", [
    ["", "Use the source"],
    ...repositories,
  ]);
  if (source.kind !== "ead")
    field(options, "Spreadsheet header rows", "header_rows", [
      ["", "Detect automatically"],
      ["1", "One"],
      ["2", "Two"],
    ]);
  const formats = make("fieldset", "");
  formats.append(make("legend", "Output files"));
  panel.append(formats);
  for (const [v, t] of [
    ["word", "Word label sheets"],
    ["csv", "CSV label rows"],
    ["html", "HTML label proofs"],
    ["excel", "Excel workbook"],
  ]) {
    const label = make("label", "");
    label.className = "check";
    const c = document.createElement("input");
    c.type = "checkbox";
    c.value = v;
    c.checked = ["word", "csv"].includes(v);
    label.append(c, document.createTextNode(t));
    formats.append(label);
  }
  let info;
  function sync() {
    choices.parentElement.hidden = scope.value === "all";
    numbering.disabled = types.value === "boxes" && boxText.value !== "range";
    first.disabled =
      numbering.disabled || numbering.value !== "continuous" || Boolean(info?.stated_folders);
    layout.disabled = types.value === "boxes";
    box.disabled = boxText.disabled = types.value === "folders";
    let items = "";
    if (info && scope.value === "boxes")
      items = " Available boxes: " + info.box_choices.join(", ") + ".";
    if (info && scope.value === "aggregates")
      items =
        " Available groups: " +
        info.aggregate_choices.map((g, i) => i + 1 + ". " + g).join(" · ") +
        ".";
    if (info)
      facts.textContent =
        info.collection +
        " · " +
        info.box_count +
        " boxes · " +
        info.folder_count +
        " folders." +
        items;
  }
  const refresh = async () => {
    info = await api().label_info(settings());
    sync();
  };
  [scope, types, numbering, boxText].forEach((n) => (n.onchange = sync));
  const bar = make("div", "");
  bar.className = "actions";
  panel.append(bar);
  bar.append(
    button("Refresh choices", refresh),
    button("Preview sheets", () =>
      execute("labels", { ...settings(), formats: ["html"] }, true),
    ),
    button("Generate labels", () => execute("labels", settings()), "primary"),
  );
  sync();
  await refresh();
}
async function execute(key, opts, previewOnly = false) {
  el("feedback").textContent = "Working on " + source.name + "…";
  const run = await api().run(selectedRoute(), key, opts);
  run.action = key;
  run.route = selectedRoute();
  runs.push(run);
  drawRun(run);
  el("feedback").textContent = run.blocked
    ? "Review the findings before continuing."
    : "Finished " + title[key].toLowerCase() + ".";
  if (previewOnly || key === "tree" || key === "pdf") {
    const index = run.files.findIndex((n) =>
      previewOnly
        ? n.endsWith(".html")
        : n.endsWith(key === "tree" ? "-tree.html" : "-review.pdf"),
    );
    if (index >= 0) await view(run, index);
  }
}
function guidance(run, preview = false) {
  const details = make("details", "");
  const labels = run.action === "labels";
  if (labels) details.className = "label-guidance";
  details.open = !preview && (run.blocked || run.action === "prepare" || labels);
  // Show the note headings beside Print without adding anything to the sheets.
  const heading = preview
    ? run.notes.map((note) => note.split("\n", 1)[0]).join(" · ")
    : "Findings and guidance (" + run.notes.length + ")";
  const list = make("ul", "");
  run.notes.forEach((note) => list.append(make("li", note)));
  details.append(make("summary", heading), list);
  return details;
}
function drawRun(run) {
  el("empty").hidden = true;
  el("save-all").disabled = false;
  const box = make("article", "");
  box.className = "run";
  box.append(
    make("h3", title[run.action] + (run.blocked ? " · stopped" : "")),
    make("p", run.source + " · " + routes[run.route]),
  );
  if (run.notes.length) box.append(guidance(run));
  const files = make("ul", "");
  files.className = "files";
  run.files.forEach((name, index) => {
    const li = make("li", "");
    li.append(button(name, () => view(run, index), "file-button"));
    if (
      !run.blocked &&
      (/-(aspace-ready\.xml|spreadsheet\.csv|marc\.xml)$/i.test(name) ||
        (run.action === "identity" && name.endsWith(".csv")) ||
        name.startsWith("original/"))
    ) {
      li.append(
        button(
          "Use as source",
          async () => accept(await api().use_output(run.token, index)),
          "use",
        ),
      );
    }
    files.append(li);
  });
  box.append(
    files,
    button("Save these files…", () => save([run.token]), "quiet"),
  );
  el("runs").prepend(box);
}
async function save(tokens) {
  const folder = await api().save(tokens);
  if (folder) el("feedback").textContent = "Saved to " + folder;
}
async function view(run, index, page = 0) {
  const data = await api().preview(run.token, index, page);
  const viewer = el("viewer"),
    pages = el("pages");
  viewer.replaceChildren();
  pages.replaceChildren();
  el("preview-title").textContent = run.files[index];
  if (data.kind === "html") {
    const frame = document.createElement("iframe");
    frame.setAttribute("sandbox", "");
    frame.title = run.files[index];
    frame.srcdoc = data.content;
    viewer.append(frame);
    if (run.action === "labels") {
      if (run.notes.length) pages.append(guidance(run, true));
      pages.append(
        button("Print these sheets…", () =>
          api().print_labels(run.token, index),
        ),
      );
    }
  } else if (data.kind === "pdf") {
    const img = document.createElement("img");
    img.src = data.image;
    img.alt = "Finding aid page " + (page + 1);
    viewer.append(img);
    const previous = button("Previous page", () => view(run, index, page - 1)),
      next = button("Next page", () => view(run, index, page + 1));
    previous.disabled = page === 0;
    next.disabled = page + 1 === data.pages;
    pages.append(
      previous,
      make("span", "Page " + (page + 1) + " of " + data.pages),
      next,
    );
  } else if (data.kind === "csv") {
    const table = make("table", "");
    for (const row of data.rows) {
      const tr = table.insertRow();
      row.forEach((c) => (tr.insertCell().textContent = c));
    }
    viewer.append(table);
    if (data.more) pages.append(make("span", "Showing the first 100 rows."));
  } else if (data.kind === "text") {
    viewer.append(make("pre", data.content));
    if (data.more)
      pages.append(make("span", "Showing the beginning of this file."));
  } else
    viewer.append(
      make(
        "p",
        "Save these files to open the document in its desktop application. Use Preview sheets to review labels here.",
      ),
    );
  if (!el("preview").open) el("preview").showModal();
}
el("choose").onclick = () =>
  perform(async () => accept(await api().choose_source()));
el("route").onchange = actions;
el("save-all").onclick = () => perform(() => save(runs.map((r) => r.token)));
el("close").onclick = () => el("preview").close();
el("templates").onclick = () => {
  el("template-panel").hidden = !el("template-panel").hidden;
};
for (const [key, name] of [
  ["yale", "Yale Custom starter CSV"],
  ["columns", "Yale Custom available columns"],
  ["native", "Native importer CSV"],
  ["workbook", "Native importer workbook"],
]) {
  el("template-actions").append(
    button(name + "…", async () => {
      const path = await api().save_template(key);
      if (path) el("feedback").textContent = "Saved " + path;
    }),
  );
}
// The window can work offline. Only the installed Workbench launcher offers updates.
function updateControls() {
  const panel = el("update-panel");
  const check = el("check-updates");
  const install = el("install-update");
  const later = el("defer-update");
  const confirmation = el("confirm-restart");
  let manual = false;
  let timer;
  let installing = false;

  function locked(value) {
    installing = value;
    document.querySelector("main").inert = value || busy;
    el("templates").disabled = value;
  }

  function render(status) {
    if (!status) return;
    const phase = status.state;
    const offered = phase === "available" || phase === "error";
    const working = ["downloading", "verifying", "restarting"].includes(phase);
    let text = "";
    if (offered) {
      text = "Archival Workbench " + status.version + " is available.";
    } else if (phase === "downloading") {
      text = "Downloading Archival Workbench " + status.version + " (" + status.mb + " MB)…";
    } else if (phase === "verifying") {
      text = "Checking the downloaded application…";
    } else if (phase === "restarting") {
      text = "Opening the updated application…";
    } else if (manual && phase === "checking") {
      text = "Checking for updates…";
    } else if (manual && phase === "current") {
      text = "You’re using the latest version of Archival Workbench.";
    } else if (manual && phase === "unavailable") {
      text = "Couldn’t verify an update. You can keep working and check again later.";
    } else if (status.restored && phase === "idle") {
      text = "The update didn’t open. Archival Workbench " + status.current + " is running again.";
    }
    el("app-version").textContent = "Version " + status.current;
    el("update-title").textContent = text;
    el("release-notes").textContent = offered ? status.notes : "";
    el("update-hint").textContent = phase === "error"
      ? "Installation failed. Your work is still open. Check your connection and available space, then retry."
      : offered ? "Save your results before restarting." : "";
    install.textContent = phase === "error" ? "Retry installation" : "Install and restart";
    el("update-actions").hidden = !offered;
    panel.hidden = !text;
    check.hidden = phase === "disabled";
    check.disabled = phase === "checking" || working;
    install.disabled = later.disabled = false;
    if (installing || working) locked(working);
    if (phase === "checking" || working) {
      timer = setTimeout(() => request("update_status"), 500);
    }
  }

  async function request(method) {
    clearTimeout(timer);
    check.disabled = install.disabled = later.disabled = true;
    try {
      render(await api()[method]());
    } catch (err) {
      locked(false);
      check.disabled = install.disabled = later.disabled = false;
      el("update-hint").textContent = method === "install_update"
        ? err.message || "Couldn’t start the update."
        : "Couldn’t check for updates. You can continue working.";
      panel.hidden = !manual && method !== "install_update";
    }
  }

  function restart() {
    if (busy || installing) return;
    locked(true);
    request("install_update");
  }
  check.onclick = () => {
    manual = true;
    request("check_updates");
  };
  install.onclick = () => {
    if (busy) {
      el("update-hint").textContent = "Wait for the current action to finish, then save your results.";
      return;
    }
    if (source || runs.length) confirmation.showModal();
    else restart();
  };
  el("restart-confirmed").onclick = () => {
    confirmation.close();
    restart();
  };
  el("keep-working").onclick = () => confirmation.close();
  later.onclick = () => request("defer_update");
  request("window_opened");
}

el("choose").disabled = true;
window.addEventListener("pywebviewready", () => {
  el("choose").disabled = false;
  updateControls();
});
