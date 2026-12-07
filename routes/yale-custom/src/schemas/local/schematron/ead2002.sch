<?xml version="1.0" encoding="UTF-8"?>
<!-- Checks the generated EAD2002 import file for required Resource and component
     description, valid dates, and complete container links. -->
<schema xmlns="http://purl.oclc.org/dsdl/schematron" queryBinding="xslt2">
  <ns uri="http://www.w3.org/2001/XMLSchema" prefix="xs"/>
  <ns uri="urn:isbn:1-931666-22-9" prefix="ead"/>

  <pattern id="resource-required">
    <rule context="ead:archdesc/ead:did">
      <assert id="SYS-001-TITLE" test="normalize-space(ead:unittitle)">The collection has no title.</assert>
      <assert id="SYS-001-ID" test="normalize-space(ead:unitid)">The collection has no identifier.</assert>
      <assert id="SYS-001-DATE" test="ead:unitdate[normalize-space() or @normal]">The collection has no date.</assert>
      <assert id="SYS-001-EXTENT" test="ead:physdesc/ead:extent[normalize-space()]">The collection has no extent.</assert>
    </rule>
  </pattern>

  <pattern id="component-required">
    <rule context="ead:c">
      <assert id="SYS-002-LEVEL" test="@level">A component has no level, so ArchivesSpace would not know what it is.</assert>
      <assert id="SYS-002-LABEL" test="ead:did/ead:unittitle[normalize-space()] or ead:did/ead:unitdate[normalize-space() or @normal]">A component has neither a title nor a date.</assert>
    </rule>
  </pattern>

  <pattern id="date-integrity">
    <rule context="ead:unitdate[@normal]">
      <let name="begin" value="substring-before(concat(@normal, '/'), '/')"/>
      <let name="end" value="substring-after(@normal, '/')"/>
      <let name="begin-calendar" value="string-join((tokenize($begin, '-'), '01', '01')[position() le 3], '-')"/>
      <let name="end-calendar" value="string-join((tokenize($end, '-'), '01', '01')[position() le 3], '-')"/>
      <let name="end-upper-bound" value="concat($end, if (matches($end, '^\d{4}$')) then '-12-31' else if (matches($end, '^\d{4}-\d{2}$')) then '-31' else '')"/>
      <assert id="DAT-005-FORMAT" test="matches(@normal, '^\d{4}(-\d{2})?(-\d{2})?(/\d{4}(-\d{2})?(-\d{2})?)?$')">A normalised date is not in a form ArchivesSpace can read. Use YYYY, YYYY-MM, YYYY-MM-DD, or two of those joined by a slash.</assert>
      <assert id="DAT-005-BEGIN" test="$begin-calendar castable as xs:date">The start of a normalised date range is not a real calendar date.</assert>
      <assert id="DAT-005-END" test="$end = '' or $end-calendar castable as xs:date">The end of a normalised date range is not a real calendar date.</assert>
      <assert id="DAT-006" test="$end = '' or not($begin-calendar castable as xs:date) or not($end-calendar castable as xs:date) or $begin-calendar le $end-upper-bound">A normalised date begins after it ends.</assert>
    </rule>
  </pattern>

  <pattern id="container-integrity">
    <rule context="ead:container">
      <assert id="STR-006" test="@type">A container has no type.</assert>
      <assert id="STR-007" test="normalize-space()">A container has no number.</assert>
    </rule>
  </pattern>

  <!-- Its own pattern, deliberately. Schematron gives a node to the first rule
       that matches it within a pattern, so a rule for ead:container[@parent]
       placed after one for ead:container would never be reached - every
       container is claimed by the broader rule first. Patterns are independent,
       so this one sees the containers again. -->
  <pattern id="container-parent">
    <rule context="ead:container[@parent]">
      <assert id="STR-009" test="parent::ead:did/ead:container[@id = current()/@parent]">A folder points at a box that is not on the same component.</assert>
    </rule>
  </pattern>


</schema>
