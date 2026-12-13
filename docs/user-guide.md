# User guide

See the [README](../README.md#quick-start) for installation and startup.

## Use the app

1. Choose the shared **Classification system** at the top of the workspace.
   The toolbar shows the selected system's documented particle-size requirements
   and reminds you that switching systems does not convert measurements. Where
   requirements are undocumented, the app says so; original project polygons
   retain their source-verification notice. Australia also shows its known overlap.
2. Under **Add samples**, use **Manual entry** to enter a name and sand, silt,
   and clay percentages, then select **Add sample**. The live composition total
   indicates whether the percentages add up to 100 and shows any difference.
   Errors appear inline. **Calculate a remaining percentage** fills the chosen
   component with 100 minus the other two; it does not normalize all values.
3. Alternatively, use **CSV upload**. **Get CSV template** provides the required
   header; add sample rows before uploading it. Map columns, review the preview,
   choose Append or Replace, then select **Import reviewed samples**. Selecting
   a file alone does not change the workspace.
   To reopen an exported results CSV, choose **Downloaded results (8 columns)**
   before selecting the file. Names and percentages are restored; classifications
   are recalculated using the currently selected system. Choose a system compatible
   with your laboratory fractions: importing does not convert measurements.
4. Explore **Triangle**, or open **Results** to review classes, labelled status
   badges, and candidate classes. The top bar counts samples that need review
   because they have no single assigned class. On narrow screens, scroll the
   table horizontally to see all columns.
   Click **need review** to open Results with **Only samples needing review**
   enabled. Select **Show all samples**, click the total sample count in the
   top bar, or turn off the filter to see all rows. Both buttons also clear the
   sample name search. **What this means** explains
   boundary, overlap and unclassified statuses. **Boundary (assigned)** means
   an edge point has one matching class and is excluded from the review count.
   Filtering does not change the triangle or CSV export, which still include
   all samples. Edit, Delete and Undo remain available for filtered rows.
5. Select **Download CSV** to export all current samples and classification
   details. **Sample labels** on the Triangle tab can be turned off for crowded
   datasets; the points remain visible.

### Chart tools

- Click or tap a sample point to highlight it and see its full name, percentages
  and classification. When several markers are close to the click, choose a
  sample from the list. Row numbers distinguish repeated names. This works in
  the main and enlarged charts, including when sample labels are hidden.
  Cancel, Escape, or clicking outside the chooser returns to the chart where
  it was opened and preserves the current highlight.
- **Enlarge** opens a larger chart using the current label controls and highlight.
- **PNG** downloads a 3000 × 2700 pixel chart with the system name and current
  highlight. All samples are included, even when Results is filtered.
- **Class key** opens plot labels and full class names beside the chart workflow.
- **Arrange sample labels** positions names around nearby points, using leader
  lines to identify each composition. Placement accounts for sample points,
  class labels and other sample labels. Ordinary labels are hidden when space
  is limited. Turn it off to show every label with simpler placement.
  Long chart names are shortened to fit, with full names in Results, CSV exports
  and the highlighted-sample summary. Points retain their exact compositions.
- **View** beside a Results row highlights that exact sample with a blue ring,
  bold label and composition summary. This also works with duplicate names and
  filtered results. The highlighted label stays visible when other labels are
  hidden. **Clear highlight** removes the selection. Changes to sample data
  clear the highlight so it cannot move to another row. Undo restores the
  previous dataset and its highlighted sample.

### Results navigation

Search sample names using a case-insensitive, literal substring. **Sort by**
orders names, percentages, classes, status or candidates; **Descending order**
reverses the direction. Missing classes remain last. **Entry order** returns to
the original row sequence. Search combines with the review filter; clicking the
top **need review** count clears the name search.

Results show 25 rows per page by default, with 50 and 100 available. Use
**Previous** and **Next** to browse. Changing search, sorting, page size, review
filter or classification system returns to page one. View, Edit and Delete
always target the original sample, regardless of table order. Exports and the
triangle include all samples. Mobile screens have sticky **Add samples** and
**View results** shortcuts.

Manual entries and uploaded samples share one dataset for the current session.
Importing appends samples by default; **Replace all current samples** replaces
the dataset when the reviewed import is submitted. **Clear all samples** clears the dataset. **Undo**
restores the dataset before the latest successful add, upload, edit, delete, or clear (one
level, within this session). Invalid input leaves that undo available. Manual
entry clears the sample name after success and rejects an identical name and
composition already in the dataset; use distinct names for replicate samples.
CSV uploads show a duplicate count and default to **Skip duplicates**. A duplicate
has the same trimmed sample name and all three percentages. Append checks both
existing samples and earlier rows in the CSV. Replace checks earlier CSV rows.
Choose **Keep duplicates** to import every supplied row. Skipping an entire
append leaves the workspace and its undo history intact. Download results before
closing the session if you want to keep them.

In **Results**, use **Edit** beside a sample name to correct its name or
percentages, then **Save changes**. Invalid edits stay in the editor with an
explanation; **Cancel** leaves the sample unchanged. **Delete** removes only
that row, even when multiple samples have the same name. Both edits and deletes
can be undone using the sample panel. Changes update the triangle, results and
CSV download together.

The interface uses a shared Bootstrap 5 theme, system fonts, and local styles
and branding assets, with no external font requests. The desktop workspace fits
the browser height: the triangle resizes and long results scroll inside their
panel. On smaller screens the layout stacks and normal page scrolling keeps
controls readable. **About & methodology** in the left panel links to local notes
covering classification behavior and the known Australian polygon overlap.

## CSV format

The template uses these column names (the order may vary):

```csv
soil,sand,silt,clay
Sample A,50,25,25
Sample B,20,20,60
Sample C,90,5,5
```

A ready-to-upload file is available at
[`examples/soil_samples.csv`](../examples/soil_samples.csv).

- `soil`: a nonblank sample name. Surrounding whitespace is removed.
- `sand`, `silt`, `clay`: numeric percentages from 0 to 100, adding up to 100
  for each sample. Use percentages, not fractions between 0 and 1.
- In **Samples (map columns)** mode, choose four distinct source columns for
  the sample name and percentages. Other columns are explicitly listed as
  excluded in the preview. Headers must be nonblank and unique.
- Use a comma separator and a decimal point for fractional percentages.

**Downloaded results (8 columns)** mode accepts exactly the four sample columns
plus `classification`, `classification_system`, `classification_status`, and
`classification_candidates`, in any order. The four saved classification fields
are discarded, and current results are recalculated. This restores sample data,
not the previous system selection or undo history. Both modes offer Append and
Replace, with single-step Undo after import.
Sample names such as `001` and `NA` are preserved as text.

Results CSVs and error reports prefix formula-like text with a tab inside the
quoted field to prevent formula evaluation in Excel. This covers values beginning
with `=`, `+`, `-`, or `@`, including leading whitespace and full-width variants.
The app removes the protective tab when reimporting sample names. Other CSV
readers may retain it, and spreadsheet handling varies by application and import
settings. [CSV injection guidance](https://owasp.org/www-community/attacks/CSV_Injection)

The preview shows the first 10 rows and up to 25 issues. **Download all errors**
exports every issue with its sample row number (excluding the header), field,
original value and explanation. Correct the source file and select it again;
no subset of an invalid file is imported. Changing CSV contents clears the staged
preview and requires selecting the file again.

Manual entries and uploads use the same measurement validation rules. Invalid
mappings, empty tables, blank sample names, nonnumeric percentages,
missing or infinite values, and percentages outside 0–100 are rejected. Invalid
totals report sample row numbers (excluding the CSV header). Rejected input
leaves existing samples intact; an upload is accepted only if all rows are valid.
The internal `read_soil_csv()` helper retains its strict four/eight-column schema
for programmatic callers; the interactive preview handles custom column mapping.

Totals use an absolute tolerance of `1e-8` percentage points to accommodate
floating-point arithmetic. Values are not normalized or rounded automatically.
This tolerance does not accommodate laboratory measurement or rounding error.


### Samples at identical positions

Samples with exactly matching sand, silt and clay percentages share a count
label on the triangle, including when sample labels are hidden. Choose
**Shared positions** above the chart to inspect every sample name at a chosen
composition. Row numbers distinguish repeated names. Counts also appear in
enlarged charts and PNG downloads. Selecting a sample with **View** in Results
still displays its name. Nearby compositions remain separate.

## Save and restore a workspace

Open **Workspace** beside Download CSV and choose **Save workspace**. The JSON
file includes all samples (including duplicates), the selected classification
system, both label options, and the highlighted sample. It also records the
application and R versions used to save it. Save again after making changes
you want to keep.

The workspace controls show **Unsaved changes** when samples or saved chart
settings differ from the last workspace save or restore. Undoing changes back
to that state clears the indicator. Results filters and unfinished entry forms
are outside the saved workspace. CSV and PNG exports leave this indicator active
because a workspace save includes the chart settings as well as the samples.

While changes are unsaved, the app requests the browser's confirmation before
refreshing or leaving. The browser controls this prompt's wording and availability.
Saving successfully generates a JSON download and clears the indicator. Check
that the download completed and keep the file before closing the session.

To resume, open **Workspace**, select the saved JSON file, check its sample count
and classification system, then choose **Restore workspace**. Restoration replaces
the current samples, selects the saved system and chart settings, clears Results
filters, and opens Triangle. Classifications are recalculated from the current
definitions. Empty workspaces can also be saved and restored.

The preview shows the saved application and R versions and flags a different
application version. Earlier workspace files also load, with a message that
version information is unavailable. Each new save records the current versions.

The app validates the file before changing session data. An unsupported file-format version,
unknown classification system, or invalid sample leaves the current workspace
intact. Immediately after restoration, **Undo** restores the previous samples,
classification system, label settings, and highlighted sample. A subsequent
sample change becomes the new single-step Undo action.

Workspace files contain sample names and percentages. Keep the downloaded file
where you normally store your sample data. CSV remains available for exporting
tabular results and importing measurements.
