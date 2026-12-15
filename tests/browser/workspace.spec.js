import { test, expect } from "playwright/test";
import { readFile, writeFile } from "node:fs/promises";

async function openWorkspace(page) {
  await page.goto("/");
  await expect(page.locator("#compositionTotal")).toContainText("100%");
  await expect(page.locator("#ternaryPlot img")).toBeVisible();
  await expect(page.getByRole("tab", { name: "Triangle", exact: true })).toHaveAttribute("aria-selected", "true");
}
async function addSample(page, name) {
  await page.locator("#sampleName").fill(name);
  await page.getByRole("button", { name: "Add sample", exact: true }).click();
  await expect(page.locator("#sampleFeedback")).toHaveText(`Added ${name}`);
}

async function clickSamplePoint(page, view, row, touch = false) {
  const image = page.locator(`#${view} img`);
  await expect.poll(() => image.evaluate((image, row) => {
    const map = JSON.parse(image.getAttribute("data-sample-points") || "{}");
    return map.points?.some(point => point.row === row) ?? false;
  }, row)).toBe(true);
  await image.scrollIntoViewIfNeeded();
  await image.evaluate(image => image.decode());
  const point = await image.evaluate((image, row) => {
    const map = JSON.parse(image.getAttribute("data-sample-points"));
    const point = map.points.find(point => point.row === row);
    const bounds = image.getBoundingClientRect();
    const canvas = document.createElement("canvas");
    canvas.width = image.naturalWidth;
    canvas.height = image.naturalHeight;
    const context = canvas.getContext("2d");
    context.drawImage(image, 0, 0);
    const pixels = context.getImageData(Math.round(point.x * image.naturalWidth) - 2,
      Math.round(point.y * image.naturalHeight) - 2, 5, 5).data;
    let visible = false;
    for (let i = 0; i < pixels.length; i += 4) {
      if (pixels[i] > 120 && pixels[i] < 210 &&
          pixels[i] > 1.6 * pixels[i + 1] && pixels[i] > 1.8 * pixels[i + 2]) visible = true;
    }
    return { x: point.x * bounds.width, y: point.y * bounds.height,
      left: bounds.left, top: bounds.top, visible };
  }, row);
  // Verify the hit target sits on the rendered marker, independently of the
  // server's coordinate calculations, before exercising the actual UI event.
  expect(point.visible).toBe(true);
  if (touch) await page.touchscreen.tap(point.left + point.x, point.top + point.y);
  else await image.click({ position: { x: point.x, y: point.y } });
}

test("fresh sessions open on Triangle and keyboard entry reaches Results", async ({ page }) => {
  await openWorkspace(page);
  await page.keyboard.press("Tab");
  await expect(page.getByRole("link", { name: "Skip to texture workspace" })).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(page.locator("#classification-workspace")).toBeFocused();
  await page.locator("#sampleName").focus();
  await page.keyboard.type("Keyboard sample");
  for (const value of ["50", "25", "25"]) {
    await page.keyboard.press("Tab");
    await page.keyboard.press("ControlOrMeta+A");
    await page.keyboard.type(value);
  }
  await page.keyboard.press("Tab");
  await expect(page.getByText("Calculate a remaining percentage", { exact: true })).toBeFocused();
  await page.keyboard.press("Tab");
  await expect(page.getByRole("button", { name: "Add sample", exact: true })).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(page.locator("#sampleFeedback")).toHaveText("Added Keyboard sample");
  await page.getByRole("button", { name: "Show all 1 samples", exact: true }).click();
  await expect(page.getByRole("tab", { name: "Results", exact: true })).toHaveAttribute("aria-selected", "true");
  await expect(page.locator(".sample-results tbody tr")).toHaveCount(1);
  await expect(page.locator(".sample-results")).toContainText("Keyboard sample");
});

test("methodology notes return to the app through the keyboard-accessible back link", async ({ page }) => {
  await openWorkspace(page);
  await page.getByText("About & methodology", { exact: true }).click();
  const notesReady = page.waitForEvent("popup");
  await page.getByRole("link", { name: "View methodology notes", exact: true }).click();
  const notes = await notesReady;
  await expect(notes.getByRole("heading", { name: "Methodology & limitations", exact: true })).toBeVisible();
  await notes.getByRole("link", { name: "← Back to Soil Texture", exact: true }).focus();
  await notes.keyboard.press("Enter");
  await expect(notes.locator("#compositionTotal")).toContainText("100%");
  await expect(notes.getByRole("tab", { name: "Triangle", exact: true })).toHaveAttribute("aria-selected", "true");
  await notes.close();
});

test("methodology back link resolves within nested deployment paths", async ({ page, request, baseURL }) => {
  const response = await request.get("/methodology.html");
  expect(response.ok()).toBe(true);
  // Render the served page at deployment URLs to exercise native relative
  // link resolution.
  await page.route("**/methodology.html*", route => route.fulfill({ response }));
  await page.setViewportSize({ width: 320, height: 640 });
  for (const path of ["/soil_texture/", "/tools/soil_texture/"]) {
    await page.goto(`${path}methodology.html?source=test#limitations`);
    const back = page.getByRole("link", { name: "← Back to Soil Texture", exact: true });
    await expect(back).toBeInViewport();
    expect(await back.evaluate(link => link.href)).toBe(new URL(path, baseURL).href);
  }
});

test("CSV mapping blocks invalid data and imports reviewed rows", async ({ page }) => {
  await openWorkspace(page);
  await page.getByRole("tab", { name: "CSV upload", exact: true }).click();
  await page.locator("#fileUpload").setInputFiles({
    name: "mapped.csv", mimeType: "text/csv",
    // The final record deliberately has no trailing newline.
    buffer: Buffer.from("Name,Sand,Silt,Wrong,Clay\n001,50,25,20,25\nField B,90,5,10,5"),
  });
  await page.locator("#map_soil").selectOption("Name");
  await page.locator("#map_clay").selectOption("Wrong");
  await expect(page.locator("#uploadStatus")).toContainText("Rows needing correction: 2 of 2");
  await expect(page.locator("#confirmImportBtn")).toBeDisabled();
  await page.locator("#map_clay").selectOption("Clay");
  await expect(page.locator("#uploadStatus")).toHaveText("2 rows are ready to import.");
  await expect(page.locator("#confirmImportBtn")).toBeEnabled();
  await page.locator("#confirmImportBtn").click();
  await expect(page.locator("#sampleFeedback")).toContainText("Imported 2 sample(s)");
  await page.getByRole("tab", { name: "Results", exact: true }).click();
  await expect(page.locator(".sample-results tbody tr")).toHaveCount(2);
  await expect(page.locator(".sample-results")).toContainText("001");
  await expect(page.locator(".sample-results")).toContainText("Field B");
});

test("editing saves results and returns keyboard focus to the row", async ({ page }) => {
  await openWorkspace(page);
  await addSample(page, "Original");
  await page.getByRole("tab", { name: "Results", exact: true }).click();
  await page.getByRole("button", { name: "Edit sample 1 Original", exact: true }).click();
  await expect(page.getByRole("dialog", { name: "Edit sample", exact: true })).toBeVisible();
  await expect(page.locator("#editSampleName")).toBeFocused();
  await page.keyboard.press("Shift+Tab");
  await expect(page.getByRole("button", { name: "Save changes", exact: true })).toBeFocused();
  await page.keyboard.press("Tab");
  await expect(page.locator("#editSampleName")).toBeFocused();
  await page.locator("#editSampleName").fill("Renamed");
  await page.locator("#editSand").fill("40");
  await page.locator("#editSilt").fill("35");
  await page.getByRole("button", { name: "Save changes", exact: true }).click();
  await expect(page.locator("#editSampleName")).toBeHidden();
  await expect(page.locator(".sample-results")).toContainText("Renamed");
  await expect(page.locator(".sample-results tbody tr").first()).toContainText("40");
  await expect(page.getByRole("button", { name: "Edit sample 1 Renamed", exact: true })).toBeFocused();
});

test("320px workspace has usable controls and no page overflow", async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 640 });
  await openWorkspace(page);
  await addSample(page, "Mobile sample");
  await page.getByRole("link", { name: "View results", exact: true }).click();
  await expect(page.getByRole("tab", { name: "Results", exact: true })).toHaveAttribute("aria-selected", "true");
  await expect(page.locator(".sample-results")).toContainText("Mobile sample");
  await expect.poll(() => page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth)).toBe(true);
  await page.getByRole("link", { name: "Add samples", exact: true }).click();
  await expect(page.locator("#sampleName")).toBeInViewport();
  const logo = await page.locator(".sidebar-logo").boundingBox();
  expect(logo.width).toBeGreaterThan(0);
  expect(logo.x + logo.width).toBeLessThanOrEqual(320);
});

test("shared positions expose every sample name", async ({ page }) => {
  await openWorkspace(page);
  await addSample(page, "First");
  await addSample(page, "Second");
  await expect(page.getByRole("button", { name: "Shared positions 1", exact: true })).toBeVisible();
  await page.locator("#showSampleLabels").uncheck();
  await page.getByRole("button", { name: "Shared positions 1", exact: true }).click();
  await expect(page.locator("#coincidentGroup")).toContainText("2 samples");
  await expect(page.locator("#coincidentSamples")).toContainText("First");
  await expect(page.locator("#coincidentSamples")).toContainText("Second");
  await page.getByRole("button", { name: "Close", exact: true }).click();
  await expect(page.locator("#coincidentGroup")).toBeHidden();
  await page.screenshot({ path: "/tmp/soil-shared-positions.png" });
});

test("nearby samples and long names render with arranged labels", async ({ page }) => {
  await openWorkspace(page);
  const longName = "A very long sample name near the sand corner of the triangle";
  await page.getByRole("tab", { name: "CSV upload", exact: true }).click();
  await page.locator("#fileUpload").setInputFiles({
    name: "nearby.csv", mimeType: "text/csv",
    buffer: Buffer.from(`soil,sand,silt,clay\nField A,50,25,25\nField B,51,24,25\nField C,49,26,25\n${longName},99,0,1\n`),
  });
  await expect(page.locator("#uploadStatus")).toHaveText("4 rows are ready to import.");
  await page.locator("#confirmImportBtn").click();
  await expect(page.locator("#sampleFeedback")).toContainText("Imported 4 sample(s)");
  await page.getByRole("tab", { name: "Results", exact: true }).click();
  await page.getByRole("button", { name: `View sample 4 ${longName}`, exact: true }).click();
  await expect(page.locator("#plotSelection")).toContainText(longName);
  await expect(page.getByLabel("Arrange sample labels", { exact: true })).toBeChecked();
  const chart = page.locator("#ternaryPlot img");
  await expect(chart).toHaveAttribute("alt", /with 4 sample points/);
  await expect.poll(() => chart.evaluate(image => image.complete && image.naturalWidth > 0)).toBe(true);
  await page.locator("#ternaryPlot").screenshot({ path: "/tmp/soil-arranged-desktop.png" });
  const desktopSource = await chart.getAttribute("src");
  await page.setViewportSize({ width: 320, height: 640 });
  await expect(chart).not.toHaveAttribute("src", desktopSource);
  await expect.poll(() => chart.evaluate(image => image.complete && image.naturalWidth > 0)).toBe(true);
  await expect(page.locator(".shiny-output-error")).toHaveCount(0);
  await expect(page.locator("#plotSelection")).toContainText(longName);
  await page.locator("#ternaryPlot").screenshot({ path: "/tmp/soil-arranged-mobile.png" });
});

test("corner markers render at full size on desktop and mobile", async ({ page }) => {
  const chart = page.locator("#ternaryPlot img");
  for (const viewport of [{ width: 1440, height: 1000 }, { width: 320, height: 640 }]) {
    await page.setViewportSize(viewport);
    // Discard the first viewport's fixture when starting the mobile session.
    if (viewport.width === 320) page.once("dialog", dialog => dialog.accept());
    await openWorkspace(page);
    // Hide labels before importing so every image containing the fixture is unlabelled.
    await page.locator("#showSampleLabels").uncheck();
    await page.getByRole("tab", { name: "CSV upload", exact: true }).click();
    await page.locator("#fileUpload").setInputFiles({
      name: "corners.csv", mimeType: "text/csv",
      buffer: Buffer.from("soil,sand,silt,clay\nInterior,50,25,25\nSand,100,0,0\nSilt,0,100,0\nClay,0,0,100\n"),
    });
    await expect(page.locator("#uploadStatus")).toHaveText("4 rows are ready to import.");
    await page.locator("#confirmImportBtn").click();
    await expect(chart).toHaveAttribute("alt", /with 4 sample points/);
    const areas = await chart.evaluate(async image => {
      await image.decode();
      const canvas = document.createElement("canvas");
      canvas.width = image.naturalWidth;
      canvas.height = image.naturalHeight;
      const context = canvas.getContext("2d");
      context.drawImage(image, 0, 0);
      function samplePixels(x, y, width, height) {
        const pixels = context.getImageData(x, y, width, height).data;
        let count = 0;
        for (let i = 0; i < pixels.length; i += 4) {
          // Isolate the rust-coloured sample fill, allowing for PNG colour profiles.
          if (pixels[i] > 120 && pixels[i] < 210 &&
              pixels[i] > 1.6 * pixels[i + 1] && pixels[i] > 1.8 * pixels[i + 2]) count++;
        }
        return count;
      }
      // Use the reference marker from this same image. A resize can produce
      // another image before a checkbox-driven render finishes.
      const reference = JSON.parse(image.getAttribute("data-sample-points")).points[0];
      const x = Math.round(reference.x * canvas.width);
      const y = Math.round(reference.y * canvas.height);
      return { total: samplePixels(0, 0, canvas.width, canvas.height),
        interior: samplePixels(x - 8, y - 8, 17, 17) };
    });
    expect(areas.interior).toBeGreaterThan(10);
    const ratio = areas.total / areas.interior;
    // Three complete corner markers plus the original interior marker should
    // have about four times the fill area, allowing for pixel alignment.
    expect(ratio).toBeGreaterThan(3.4);
    expect(ratio).toBeLessThan(4.6);
  }
});

test("saved workspace restores a fresh session and supports full undo", async ({ page, context }, testInfo) => {
  await openWorkspace(page);
  await addSample(page, "Saved sample");
  await page.locator("#dataset").selectOption("USDA");
  await page.locator("#showSampleLabels").uncheck();
  await page.locator("#avoidLabelOverlap").uncheck();
  await page.getByRole("tab", { name: "Results", exact: true }).click();
  await page.getByRole("button", { name: "View sample 1 Saved sample", exact: true }).click();
  await expect(page.locator("#plotSelection")).toContainText("Saved sample");
  await page.getByRole("button", { name: "Workspace", exact: true }).click();
  const downloadReady = page.waitForEvent("download");
  await page.locator("#downloadWorkspace").click();
  const saved = testInfo.outputPath("workspace.json");
  await (await downloadReady).saveAs(saved);
  const workspace = JSON.parse(await readFile(saved, "utf8"));
  expect(workspace.version).toBe(2);
  expect(workspace.application.version).toMatch(/^\d+\.\d+/);
  expect(workspace.application.r_version).toMatch(/^\d+\.\d+/);

  const restored = await context.newPage();
  await openWorkspace(restored);
  await addSample(restored, "Previous sample");
  await restored.getByRole("button", { name: "Workspace", exact: true }).click();
  await restored.locator("#workspaceUpload").setInputFiles(saved);
  await expect(restored.locator("#workspacePreview")).toContainText("1 sample(s)");
  await expect(restored.locator("#workspacePreview")).toContainText(
    `Saved with Soil Texture Triangle ${workspace.application.version} using R ${workspace.application.r_version}`);
  await restored.getByRole("button", { name: "Restore workspace", exact: true }).click();
  await expect(restored.locator("#workspaceUpload")).toBeHidden();
  await expect(restored.locator("#dataset")).toHaveValue("USDA");
  await expect(restored.locator("#showSampleLabels")).not.toBeChecked();
  await expect(restored.locator("#avoidLabelOverlap")).not.toBeChecked();
  await expect(restored.locator("#plotSelection")).toContainText("Saved sample");
  await restored.getByRole("tab", { name: "Results", exact: true }).click();
  await expect(restored.locator(".sample-results")).toContainText("Saved sample");
  await expect(restored.locator(".sample-results")).not.toContainText("Previous sample");

  await restored.locator("#undoDataBtn").click();
  await expect(restored.locator("#dataset")).toHaveValue("New Zealand");
  await expect(restored.locator("#showSampleLabels")).toBeChecked();
  await expect(restored.locator("#avoidLabelOverlap")).toBeChecked();
  await expect(restored.locator(".sample-results")).toContainText("Previous sample");
  await restored.setViewportSize({ width: 320, height: 640 });
  await restored.getByRole("button", { name: "Workspace", exact: true }).click();
  await expect(restored.locator("#workspaceUpload")).toBeAttached();
  const earlier = { ...workspace, application: { ...workspace.application, version: "0.0.0" } };
  await restored.locator("#workspaceUpload").setInputFiles({
    name: "earlier.json", mimeType: "application/json", buffer: Buffer.from(JSON.stringify(earlier)),
  });
  await expect(restored.locator("#workspacePreview")).toContainText("different app version");
  await expect(restored.locator("#workspacePreview")).toContainText(
    `recalculated using Soil Texture Triangle ${workspace.application.version}`);
  const legacy = { ...workspace, version: 1 };
  delete legacy.application;
  await restored.locator("#workspaceUpload").setInputFiles({
    name: "legacy.json", mimeType: "application/json", buffer: Buffer.from(JSON.stringify(legacy)),
  });
  await expect(restored.locator("#workspacePreview")).toContainText("no application version information");
  await expect(restored.locator("#restoreWorkspace")).toBeEnabled();
  await expect.poll(() => restored.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth)).toBe(true);
  await restored.locator("#workspaceUpload").setInputFiles({
    name: "broken.json", mimeType: "application/json", buffer: Buffer.from("{broken"),
  });
  await expect(restored.locator("#workspaceError")).toContainText("Could not read");
  await expect(restored.locator("#restoreWorkspace")).toHaveCount(0);
  await restored.getByRole("button", { name: "Close", exact: true }).click();
  await expect(restored.locator(".sample-results")).toContainText("Previous sample");
  await restored.close();
});

for (const format of ["csv", "json"]) {
  test(`${format} imports reject forged server paths and recover with a genuine upload`, async ({ page }, testInfo) => {
    const csv = format === "csv";
    const inputId = csv ? "fileUpload" : "workspaceUpload";
    const error = page.locator(csv ? "#uploadError" : "#workspaceError");
    const preview = page.locator(csv ? "#uploadPreview" : "#workspacePreview");
    const confirm = page.locator(csv ? "#confirmImportBtn" : "#restoreWorkspace");
    const contents = csv ? "soil,sand,silt,clay\nServer-only sample,50,25,25\n" : JSON.stringify({
      format: "soil-texture-workspace", version: 1,
      samples: [{ soil: "Server-only sample", sand: 50, silt: 25, clay: 25 }],
      classification_system: "New Zealand",
      chart: { show_labels: true, avoid_overlap: true, selected_row: null },
    });
    const path = testInfo.outputPath(`server-only.${format}`);
    await writeFile(path, contents);
    const forged = {
      name: `server-only.${format}`, size: Buffer.byteLength(contents),
      type: csv ? "text/csv" : "application/json", datapath: path,
    };
    await openWorkspace(page);
    await addSample(page, "Existing sample");
    if (csv) {
      await page.getByRole("tab", { name: "CSV upload", exact: true }).click();
    } else {
      await page.getByRole("button", { name: "Workspace", exact: true }).click();
    }
    // The fixture exists on the server but has never passed through an upload.
    await page.evaluate(({ inputId, forged }) => {
      Shiny.setInputValue(inputId, forged, { priority: "event" });
    }, { inputId, forged });
    await expect(error).toHaveText("Choose a file uploaded in this session using Browse.");
    await expect(preview).toBeEmpty();
    await expect(confirm).toHaveCount(0);

    // A later forged message must also invalidate an existing valid preview.
    await page.locator(`#${inputId}`).setInputFiles(path);
    await expect(confirm).toBeEnabled();
    await expect(error).toBeEmpty();
    await page.evaluate(({ inputId, forged }) => {
      Shiny.setInputValue(inputId, forged, { priority: "event" });
    }, { inputId, forged });
    await expect(error).toHaveText("Choose a file uploaded in this session using Browse.");
    await expect(preview).toBeEmpty();
    await expect(confirm).toHaveCount(0);
    await page.evaluate(csv => {
      Shiny.setInputValue(csv ? "confirmImportBtn" : "restoreWorkspace", 1, { priority: "event" });
    }, csv);
    await expect(page.locator("#sampleFeedback")).toHaveText("Added Existing sample");

    await page.locator(`#${inputId}`).setInputFiles(path);
    await expect(confirm).toBeEnabled();
    await expect(error).toBeEmpty();
    await confirm.click();
    await expect(page.locator("#sampleFeedback")).toContainText(csv ? "Imported 1 sample(s)" : "Restored workspace");
    await page.getByRole("tab", { name: "Results", exact: true }).click();
    await expect(page.locator(".sample-results")).toContainText("Server-only sample");
    await page.locator("#undoDataBtn").click();
    await expect(page.locator(".sample-results")).toContainText("Existing sample");
    await expect(page.locator(".sample-results")).not.toContainText("Server-only sample");
  });
}

test("unsaved workspace warns before leaving and saving clears the warning", async ({ page }) => {
  await openWorkspace(page);
  const status = page.locator("#workspaceSaveStatus");
  await expect(status).toHaveText("No unsaved changes");
  await addSample(page, "Keep this sample");
  await expect(status).toContainText("Unsaved changes");
  await page.screenshot({ path: "/tmp/soil-unsaved-desktop.png" });
  await page.setViewportSize({ width: 320, height: 640 });
  await expect.poll(() => page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth)).toBe(true);
  await page.screenshot({ path: "/tmp/soil-unsaved-mobile.png" });
  await page.setViewportSize({ width: 1440, height: 1000 });

  const prompted = page.waitForEvent("dialog");
  await page.evaluate(() => { setTimeout(() => window.location.reload(), 0); });
  const dialog = await prompted;
  expect(dialog.type()).toBe("beforeunload");
  await dialog.dismiss();
  await expect(page.locator("#sampleFeedback")).toHaveText("Added Keep this sample");
  await expect(status).toContainText("Unsaved changes");

  const csvDownload = page.waitForEvent("download");
  await page.locator("#downloadDataBtn").click();
  expect(await (await csvDownload).failure()).toBeNull();
  await expect(status).toContainText("Unsaved changes");

  await page.getByRole("tab", { name: "Results", exact: true }).click();
  await page.getByRole("button", { name: "View sample 1 Keep this sample", exact: true }).click();
  await expect(page.locator("#plotSelection")).toContainText("Keep this sample");
  await page.getByRole("button", { name: "Workspace", exact: true }).click();
  const workspaceDownload = page.waitForEvent("download");
  await page.locator("#downloadWorkspace").click();
  expect(await (await workspaceDownload).failure()).toBeNull();
  await expect(status).toHaveText("No unsaved changes");
  await page.getByRole("button", { name: "Close", exact: true }).click();
  await page.locator("#showSampleLabels").uncheck();
  await expect(status).toContainText("Unsaved changes");
  await page.locator("#showSampleLabels").check();
  await expect(status).toHaveText("No unsaved changes");

  await addSample(page, "Undo this sample");
  await expect(status).toContainText("Unsaved changes");
  await expect(page.locator("#clearPlotSelection")).toHaveCount(0);
  await page.locator("#undoDataBtn").click();
  await expect(page.locator("#plotSelection")).toContainText("Keep this sample");
  await expect(page.locator("#clearPlotSelection")).toBeVisible();
  await expect(status).toHaveText("No unsaved changes");
  const unexpectedDialogs = [];
  const acceptUnexpected = async dialog => {
    unexpectedDialogs.push(dialog.type());
    await dialog.accept();
  };
  page.on("dialog", acceptUnexpected);
  await page.reload();
  await expect(status).toHaveText("No unsaved changes");
  page.off("dialog", acceptUnexpected);
  expect(unexpectedDialogs).toEqual([]);
});

test("chart clicks select isolated, nearby and coincident samples in both views", async ({ page }) => {
  await openWorkspace(page);
  await page.getByRole("tab", { name: "CSV upload", exact: true }).click();
  await page.locator("#fileUpload").setInputFiles({
    name: "clicks.csv", mimeType: "text/csv",
    buffer: Buffer.from("soil,sand,silt,clay\nSame,50,25,25\nSame,50,25,25\n<Nearby>,51,24,25\nCorner,100,0,0\n"),
  });
  await expect(page.locator("#uploadStatus")).toHaveText("4 rows are ready to import.");
  await page.getByLabel("Keep duplicates", { exact: true }).check();
  await page.locator("#confirmImportBtn").click();
  await expect(page.locator("#sampleFeedback")).toContainText("Imported 4 sample(s)");
  await page.locator("#showSampleLabels").uncheck();
  await clickSamplePoint(page, "ternaryPlot", 4);
  await expect(page.locator("#plotSelection")).toContainText("Corner");
  await expect(page.locator("#plotSelection")).toContainText("sand 100%");
  await page.locator("#ternaryPlot img").click({ position: { x: 5, y: 5 } });
  await expect(page.locator("#plotSelection")).toContainText("Corner");
  await clickSamplePoint(page, "ternaryPlot", 1);
  await expect(page.locator("#clickedSampleRow option")).toHaveCount(3);
  await expect(page.locator("#clickedSampleRow")).toContainText("1. Same");
  await expect(page.locator("#clickedSampleRow")).toContainText("2. Same");
  await expect(page.locator("#clickedSampleRow")).toContainText("3. <Nearby>");
  await page.locator("#clickedSampleRow").selectOption("2");
  await page.getByRole("button", { name: "Highlight sample", exact: true }).click();
  await expect(page.locator("#clickedSampleRow")).toBeHidden();
  await expect(page.locator("#classification-workspace")).toBeFocused();
  await expect(page.locator("#plotSelection")).toContainText("Same");
  await page.getByRole("button", { name: "Enlarge", exact: true }).click();
  await clickSamplePoint(page, "enlargedPlot", 1);
  await page.locator("#clickedSampleRow").selectOption("3");
  await page.getByRole("button", { name: "Highlight sample", exact: true }).click();
  await expect(page.locator("#enlargedSelection")).toContainText("<Nearby>");
  await clickSamplePoint(page, "enlargedPlot", 4);
  await expect(page.locator("#enlargedSelection")).toContainText("Corner");
  await expect(page.locator("#enlargedSelection p")).toBeInViewport();
  await page.screenshot({ path: "/tmp/soil-click-enlarged.png" });
  await page.getByRole("button", { name: "Close", exact: true }).click();
  await expect(page.locator("#plotSelection")).toContainText("Corner");
});

for (const viewport of [{ width: 1440, height: 1000 }, { width: 320, height: 640 }]) {
  test(`dialogs have accessible names and restore keyboard focus at ${viewport.width}px`, async ({ page }) => {
    await page.setViewportSize(viewport);
    await openWorkspace(page);
    await addSample(page, "First");
    await addSample(page, "Second");
    for (const [button, title] of [
      ["Workspace", "Save or restore workspace"],
      ["Shared positions 1", "Samples at shared positions"],
      ["Class key", "Class key"],
      ["Enlarge", "Enlarged triangle"],
    ]) {
      const opener = page.getByRole("button", { name: button, exact: true });
      await opener.focus();
      await page.keyboard.press("Enter");
      const dialog = page.getByRole("dialog", { name: title, exact: true });
      await expect(dialog).toHaveAttribute("aria-modal", "true");
      await expect(dialog.getByRole("heading", { name: title, exact: true })).toBeFocused();
      const close = dialog.getByRole("button", { name: "Close", exact: true });
      // Moving backwards from the heading wraps to the last control.
      await page.keyboard.press("Shift+Tab");
      await expect(close).toBeFocused();
      await page.keyboard.press("Tab");
      await expect.poll(() => dialog.evaluate(modal => modal.contains(document.activeElement))).toBe(true);
      await page.keyboard.press("Escape");
      await expect(dialog).toHaveCount(0);
      await expect(opener).toBeFocused();

      await page.keyboard.press("Enter");
      await expect(dialog.getByRole("heading", { name: title, exact: true })).toBeFocused();
      await close.focus();
      await page.keyboard.press("Enter");
      await expect(dialog).toHaveCount(0);
      await expect(opener).toBeFocused();
    }
  });

  test(`cancelling the sample chooser returns to its chart at ${viewport.width}px`, async ({ page }) => {
    await page.setViewportSize(viewport);
    await openWorkspace(page);
    await page.getByRole("tab", { name: "CSV upload", exact: true }).click();
    await page.locator("#fileUpload").setInputFiles({
      name: "shared.csv", mimeType: "text/csv",
      buffer: Buffer.from("soil,sand,silt,clay\nFirst,50,25,25\nSecond,50,25,25\nCorner,100,0,0\n"),
    });
    await expect(page.locator("#uploadStatus")).toHaveText("3 rows are ready to import.");
    await page.locator("#confirmImportBtn").click();
    await clickSamplePoint(page, "ternaryPlot", 3);
    await expect(page.locator("#plotSelection")).toContainText("Corner");

    for (const view of ["ternaryPlot", "enlargedPlot"]) {
      if (view === "enlargedPlot") await page.getByRole("button", { name: "Enlarge", exact: true }).click();
      for (const dismissal of ["Cancel", "Escape", "backdrop"]) {
        await clickSamplePoint(page, view, 1);
        const chooser = page.getByRole("dialog", { name: "Choose a sample", exact: true });
        await expect(chooser).toBeVisible();
        await expect(page.locator("#clickedSampleRow")).toBeFocused();
        await page.keyboard.press("Shift+Tab");
        await expect(chooser.getByRole("button", { name: "Highlight sample", exact: true })).toBeFocused();
        await page.keyboard.press("Tab");
        await expect(page.locator("#clickedSampleRow")).toBeFocused();
        await expect(page.locator("#clickedSampleRow option")).toHaveCount(2);
        await page.locator("#clickedSampleRow").selectOption("2");
        if (dismissal === "Cancel") {
          await page.getByRole("button", { name: "Cancel", exact: true }).click();
        } else if (dismissal === "Escape") {
          await page.getByRole("button", { name: "Cancel", exact: true }).focus();
          await page.keyboard.press("Escape");
        } else {
          await page.locator("#shiny-modal").click({ position: { x: 2, y: 2 } });
        }
        await expect(page.locator("#clickedSampleRow")).toHaveCount(0);
        await expect(page.locator("#plotSelection")).toContainText("Corner");
        if (view === "enlargedPlot") {
          const enlarged = page.getByRole("dialog", { name: "Enlarged triangle", exact: true });
          await expect(enlarged.getByRole("heading", { name: "Enlarged triangle", exact: true })).toBeFocused();
          await expect(page.locator("#enlargedPlot img")).toBeVisible();
          await expect(page.locator("#enlargedSelection")).toContainText("Corner");
          await expect(page.locator("#shiny-modal")).toHaveCount(1);
          await expect(page.locator(".modal-backdrop")).toHaveCount(1);
        } else {
          await expect(page.locator("#shiny-modal")).toHaveCount(0);
          await expect(page.locator("#classification-workspace")).toBeFocused();
        }
      }
    }
    await clickSamplePoint(page, "enlargedPlot", 1);
    await page.locator("#clickedSampleRow").selectOption("2");
    await page.getByRole("button", { name: "Highlight sample", exact: true }).click();
    await expect(page.locator("#enlargedSelection")).toContainText("Second");
    await expect(page.getByRole("heading", { name: "Enlarged triangle", exact: true })).toBeFocused();
    await page.getByRole("button", { name: "Close", exact: true }).click();
    await expect(page.locator("#shiny-modal")).toHaveCount(0);
    await expect(page.locator(".modal-backdrop")).toHaveCount(0);
    await expect(page.locator("#plotSelection")).toContainText("Second");
    await expect(page.getByRole("button", { name: "Enlarge", exact: true })).toBeFocused();
  });
}

test("sample hit targets follow resizing and high-DPI touch input", async ({ browser }) => {
  const context = await browser.newContext({ viewport: { width: 320, height: 640 }, deviceScaleFactor: 2, hasTouch: true });
  const page = await context.newPage();
  await openWorkspace(page);
  await addSample(page, "Touch sample");
  await clickSamplePoint(page, "ternaryPlot", 1, true);
  await expect(page.locator("#plotSelection")).toContainText("Touch sample");
  await page.getByRole("button", { name: "Clear highlight", exact: true }).click();
  await page.setViewportSize({ width: 1100, height: 800 });
  await page.locator("#dataset").selectOption("USDA");
  await expect(page.locator("#ternaryPlot img")).toHaveAttribute("alt", /USDA/);
  await clickSamplePoint(page, "ternaryPlot", 1, true);
  await expect(page.locator("#plotSelection")).toContainText("Touch sample");
  await context.close();
});
