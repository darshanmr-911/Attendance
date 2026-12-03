from io import BytesIO
from textwrap import wrap
from xml.etree import ElementTree
from zipfile import ZIP_DEFLATED, ZipFile


def xlsx_bytes(headers, rows):
    namespace = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
    relationships = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    package_relationships = "http://schemas.openxmlformats.org/package/2006/relationships"
    content_types = "http://schemas.openxmlformats.org/package/2006/content-types"
    ElementTree.register_namespace("", namespace)
    ElementTree.register_namespace("r", relationships)

    sheet = ElementTree.Element(f"{{{namespace}}}worksheet")
    sheet_data = ElementTree.SubElement(sheet, f"{{{namespace}}}sheetData")

    def all_rows():
        yield headers
        yield from rows

    for row_number, values in enumerate(all_rows(), start=1):
        row = ElementTree.SubElement(
            sheet_data, f"{{{namespace}}}row", {"r": str(row_number)}
        )
        for column_number, value in enumerate(values, start=1):
            cell = ElementTree.SubElement(
                row,
                f"{{{namespace}}}c",
                {"r": f"{_column_name(column_number)}{row_number}", "t": "inlineStr"},
            )
            inline = ElementTree.SubElement(cell, f"{{{namespace}}}is")
            text = ElementTree.SubElement(
                inline,
                f"{{{namespace}}}t",
                {"{http://www.w3.org/XML/1998/namespace}space": "preserve"},
            )
            text.text = "" if value is None else str(value)

    workbook = ElementTree.Element(f"{{{namespace}}}workbook")
    sheets = ElementTree.SubElement(workbook, f"{{{namespace}}}sheets")
    ElementTree.SubElement(
        sheets,
        f"{{{namespace}}}sheet",
        {"name": "Attendance", "sheetId": "1", f"{{{relationships}}}id": "rId1"},
    )
    workbook_rels = ElementTree.Element(f"{{{package_relationships}}}Relationships")
    ElementTree.SubElement(
        workbook_rels,
        f"{{{package_relationships}}}Relationship",
        {
            "Id": "rId1",
            "Type": "http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet",
            "Target": "worksheets/sheet1.xml",
        },
    )
    root_rels = ElementTree.Element(f"{{{package_relationships}}}Relationships")
    ElementTree.SubElement(
        root_rels,
        f"{{{package_relationships}}}Relationship",
        {
            "Id": "rId1",
            "Type": "http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument",
            "Target": "xl/workbook.xml",
        },
    )
    types = ElementTree.Element(f"{{{content_types}}}Types")
    ElementTree.SubElement(
        types,
        f"{{{content_types}}}Default",
        {
            "Extension": "rels",
            "ContentType": "application/vnd.openxmlformats-package.relationships+xml",
        },
    )
    ElementTree.SubElement(
        types,
        f"{{{content_types}}}Default",
        {"Extension": "xml", "ContentType": "application/xml"},
    )
    ElementTree.SubElement(
        types,
        f"{{{content_types}}}Override",
        {
            "PartName": "/xl/workbook.xml",
            "ContentType": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml",
        },
    )
    ElementTree.SubElement(
        types,
        f"{{{content_types}}}Override",
        {
            "PartName": "/xl/worksheets/sheet1.xml",
            "ContentType": "application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml",
        },
    )

    output = BytesIO()
    with ZipFile(output, "w", ZIP_DEFLATED) as workbook_file:
        workbook_file.writestr("[Content_Types].xml", _xml_bytes(types))
        workbook_file.writestr("_rels/.rels", _xml_bytes(root_rels))
        workbook_file.writestr("xl/workbook.xml", _xml_bytes(workbook))
        workbook_file.writestr("xl/_rels/workbook.xml.rels", _xml_bytes(workbook_rels))
        workbook_file.writestr("xl/worksheets/sheet1.xml", _xml_bytes(sheet))
    return output.getvalue()


def pdf_bytes(headers, rows, filters=()):
    filter_lines = []
    for applied_filter in filters:
        filter_lines.extend(wrap(str(applied_filter), 100) or [""])
    column_headings = wrap(" | ".join(headers), 100)
    prefix = [
        "AttendAlert Attendance Report",
        *filter_lines,
        *column_headings,
        "-" * 100,
    ]
    page_lines = []
    lines = list(prefix)
    row_count = 0
    for row in rows:
        row_count += 1
        record_lines = wrap(
            " | ".join("" if value is None else str(value) for value in row),
            100,
        ) or [""]
        if len(lines) + len(record_lines) > 62 and len(lines) > len(prefix):
            page_lines.append(lines)
            lines = list(prefix)
        lines.extend(record_lines)
    if row_count == 0:
        lines.append("No attendance records matched these filters.")
    page_lines.append(lines)

    font_id = 3 + len(page_lines) * 2
    objects = [None] * (font_id + 1)
    page_ids = [3 + index * 2 for index in range(len(page_lines))]
    objects[1] = b"<< /Type /Catalog /Pages 2 0 R >>"
    children = " ".join(f"{page_id} 0 R" for page_id in page_ids)
    objects[2] = f"<< /Type /Pages /Kids [{children}] /Count {len(page_ids)} >>".encode()
    objects[font_id] = (
        b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica "
        b"/Encoding /WinAnsiEncoding >>"
    )

    for index, content_lines in enumerate(page_lines):
        page_id = page_ids[index]
        content_id = page_id + 1
        commands = ["BT", "/F1 9 Tf", "40 800 Td", "12 TL"]
        for line in content_lines:
            commands.append(f"({_pdf_text(line)}) Tj T*")
        commands.append("ET")
        stream = "\n".join(commands).encode("cp1252", errors="replace")
        objects[page_id] = (
            f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] "
            f"/Resources << /Font << /F1 {font_id} 0 R >> >> "
            f"/Contents {content_id} 0 R >>"
        ).encode()
        objects[content_id] = (
            f"<< /Length {len(stream)} >>\nstream\n".encode()
            + stream
            + b"\nendstream"
        )

    output = BytesIO()
    output.write(b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
    offsets = [0]
    for object_id in range(1, len(objects)):
        offsets.append(output.tell())
        output.write(f"{object_id} 0 obj\n".encode())
        output.write(objects[object_id])
        output.write(b"\nendobj\n")
    xref_position = output.tell()
    output.write(f"xref\n0 {len(objects)}\n".encode())
    output.write(b"0000000000 65535 f \n")
    for offset in offsets[1:]:
        output.write(f"{offset:010d} 00000 n \n".encode())
    output.write(
        (
            f"trailer\n<< /Size {len(objects)} /Root 1 0 R >>\n"
            f"startxref\n{xref_position}\n%%EOF\n"
        ).encode()
    )
    return output.getvalue()


def _column_name(number):
    name = ""
    while number:
        number, remainder = divmod(number - 1, 26)
        name = chr(65 + remainder) + name
    return name


def _xml_bytes(element):
    return ElementTree.tostring(element, encoding="utf-8", xml_declaration=True)


def _pdf_text(value):
    value = value.encode("cp1252", errors="replace").decode("cp1252")
    value = "".join(char if char >= " " else " " for char in value)
    return value.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")
