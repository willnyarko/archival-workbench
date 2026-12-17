<?xml version="1.0" encoding="UTF-8"?>
<!-- Report native CSV or EAD input issues before ArchivesSpace validation
     against the target repository. -->
<xsl:stylesheet version="3.0"
  xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:csv="urn:yale:csv:1"
  xmlns:car="urn:yale:canonical-archival-record:1"
  xmlns:m="urn:yale:bulk-import-workflow:local"
  exclude-result-prefixes="xs csv car m">

  <xsl:include href="../lib/native-csv.xsl"/>
  <xsl:include href="../lib/native-vocabularies.xsl"/>
  <xsl:include href="../reader/ead-to-canonical.xsl"/>
  <xsl:output method="xml" indent="yes" encoding="UTF-8"/>

  <!-- The selected Project-panel file is passed as input-uri by the scenario. -->
  <xsl:param name="input-uri" as="xs:string" select="''"/>

  <!-- Two kinds of file reach this scenario. A spreadsheet is validated row by row, below. An EAD
       export is reported on its own terms instead: reading it as a spreadsheet would fail every
       line and say nothing true. The EAD branch reuses the reader the rest of the pipeline uses,
       so what it reports is what a flattened spreadsheet would actually contain. -->
  <xsl:template match="/transform-input">
    <xsl:if test="normalize-space($input-uri) = ''">
      <xsl:message terminate="yes">No input file. Right-click a CSV or EAD file in the Project panel and run Check against importer rules.</xsl:message>
    </xsl:if>
    <xsl:choose>
      <xsl:when test="m:is-ead-kind(m:detect-source-kind($input-uri, 'native-importer-csv'))">
        <xsl:call-template name="m:report-ead"/>
      </xsl:when>
      <xsl:otherwise>
        <!-- A document node, not a bare element: the templates below match at the root. -->
        <xsl:variable name="driver" as="document-node()">
          <xsl:document>
            <native-importer-csv href="{$input-uri}"/>
          </xsl:document>
        </xsl:variable>
        <xsl:apply-templates select="$driver"/>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:template>

  <xsl:template name="m:report-ead">
    <xsl:variable name="ead-root" select="doc($input-uri)/*" as="element()"/>
    <xsl:variable name="record" as="element(car:record)">
      <xsl:call-template name="m:ead-to-canonical">
        <xsl:with-param name="ead-root" select="$ead-root"/>
        <xsl:with-param name="source-name" select="$input-uri"/>
      </xsl:call-template>
    </xsl:variable>
    <xsl:variable name="components" select="$record//car:component" as="element(car:component)*"/>
    <xsl:variable name="res-uri" select="normalize-space(string(($record/car:resource/car:identifier[@kind = 'aspace-resource-uri'])[1]))" as="xs:string"/>
    <xsl:variable name="unnormalised" select="count($record//car:date[not(@normal)])" as="xs:integer"/>
    <xsl:variable name="issues" as="element(issue)*">
      <xsl:if test="empty($components)">
        <issue severity="error" id="NAT-EAD-000">This EAD has no components in it, so flattening it would give you an empty spreadsheet.</issue>
      </xsl:if>
      <xsl:if test="$res-uri = ''">
        <issue severity="info" id="NAT-EAD-002">
          <xsl:value-of select="if (m:ead-kind-of($ead-root) != 'ead3')
            then 'Currently Yale''s EAD2002 exports from ArchivesSpace do not include the ArchivesSpace Resource URI and ID.'
            else 'This export has no ArchivesSpace Resource URI.'"/>
        </issue>
      </xsl:if>
      <xsl:if test="$unnormalised gt 0">
        <issue severity="info" id="NAT-EAD-003">
          <xsl:value-of select="concat($unnormalised, ' dates have no normalised form.')"/>
        </issue>
      </xsl:if>
      <xsl:variable name="dao-role" select="count($ead-root//*[local-name() = 'dao'][@role])" as="xs:integer"/>
      <xsl:if test="$dao-role gt 0 and m:ead-kind-of($ead-root) = 'ead3'">
        <issue severity="warning" id="NAT-EAD-004">
      <xsl:value-of select="concat('This EAD3 puts a role attribute on ', $dao-role,
            ' digital object link', (if ($dao-role = 1) then '' else 's'),
            '. EAD3 defines linkrole instead, so a strict EAD3 validator may reject the file.')"/>
        </issue>
      </xsl:if>
      <xsl:variable name="dao-total" as="xs:integer" select="count($ead-root//*[local-name() = ('daoset', 'daogrp') or (local-name() = 'dao' and not(parent::*[local-name() = ('daoset', 'daogrp')]))])"/>
      <xsl:variable name="dao-left" select="$dao-total - count($record//car:component/car:digitalobject)" as="xs:integer"/>
      <xsl:if test="$dao-left gt 0">
        <issue severity="info" id="NAT-EAD-005">
          <xsl:value-of select="concat($dao-left, ' of ', $dao-total, ' digital objects fall outside the native template, which holds one digital object per component. They remain in the source EAD.')"/>
        </issue>
      </xsl:if>
      <xsl:variable name="untyped" as="element(car:container)*" select="$record//car:component/car:container[lower-case(normalize-space(@type)) != 'oversize'][not(m:native-vocabulary-accepts('container_type', m:native-container-label(normalize-space(@type))))]"/>
      <xsl:if test="exists($untyped)">
        <issue severity="info" id="NAT-EAD-006">
          <xsl:value-of select="concat(count($untyped), (if (count($untyped) = 1) then ' container has a type' else ' containers have types'), ' outside the Yale TEST vocabulary snapshot (', string-join(distinct-values($untyped/lower-case(normalize-space(@type))), ', '), '). They remain in the source EAD and are omitted from the CSV; review the type before flattening.')"/>
        </issue>
      </xsl:if>
      <xsl:if test="exists($record//car:component/car:container[lower-case(normalize-space(@type)) = 'oversize'])">
        <issue severity="warning" id="NAT-EAD-007">The CSV retains the source's generic Oversize container type, but it is absent from the Yale TEST vocabulary snapshot. Review the physical container and choose the intended type before loading; no box or folder type is inferred.</issue>
      </xsl:if>
    </xsl:variable>
    <validation-report
      source="{$input-uri}"
      format="{m:ead-kind-of($ead-root)}"
      components="{count($components)}"
      error-count="{count($issues[@severity = 'error'])}"
      warning-count="{count($issues[@severity = 'warning'])}"
      info-count="{count($issues[@severity = 'info'])}">
      <xsl:if test="$res-uri != ''">
        <xsl:attribute name="resource-uri" select="$res-uri"/>
      </xsl:if>
      <xsl:copy-of select="$issues"/>
    </validation-report>
  </xsl:template>

  <xsl:template match="/native-importer-csv">
    <xsl:variable name="table" select="m:csv-table(.)" as="element(csv:table)"/>
    <xsl:variable name="headers" select="m:row-fields($table/csv:record[1]) ! replace(., '^\s+|\s+$', '')" as="xs:string*"/>
    <xsl:variable name="candidates" select="m:native-data-rows($table)" as="element(csv:record)*"/>
    <xsl:variable name="rows" select="$candidates[normalize-space(csv:field[1]) = '']" as="element(csv:record)*"/>
    <xsl:variable name="duplicate-codes" as="xs:string*" select="distinct-values($headers[. != ''])
      [let $code := . return count(index-of($headers, $code)) gt 1]"/>
    <xsl:variable name="file-issues" as="element(issue)*">
      <xsl:if test="$table/@quote-balanced = 'false' or $table/@malformed = 'true'">
        <issue severity="error" id="NAT-CSV-001">The CSV has an unclosed or misplaced quote. Reopen the source in your spreadsheet editor and save a fresh UTF-8 CSV.</issue>
      </xsl:if>
      <xsl:if test="not(contains($headers[1], 'ArchivesSpace field code'))">
        <issue severity="error" id="NAT-CSV-002" row="1" field="column A">Put the ArchivesSpace field-code header row first. Its first cell must contain “ArchivesSpace field code”.</issue>
      </xsl:if>
      <xsl:if test="exists($duplicate-codes)">
        <issue severity="error" id="NAT-CSV-003" row="1">
          <xsl:value-of select="concat('Each field code in row 1 must be unique. Remove or correct duplicate codes: ', string-join($duplicate-codes, ', '), '.')"/>
        </issue>
      </xsl:if>
    </xsl:variable>
    <xsl:variable name="issues" as="element(issue)*">
      <xsl:sequence select="$file-issues"/>
      <xsl:if test="empty($file-issues)">
        <xsl:for-each select="$candidates[normalize-space(csv:field[1]) != '']">
          <issue severity="error" id="NAT-CSV-004" row="{@number}" field="column A">ArchivesSpace skips this row because column A has a value. Clear that cell to import the row, or remove the row if it is only a note to yourself.</issue>
        </xsl:for-each>
        <xsl:if test="empty($candidates)">
          <issue severity="error" id="NAT-CSV-005">The spreadsheet has no data rows. Add at least one component below the headers.</issue>
        </xsl:if>
        <xsl:for-each select="$rows">
          <xsl:variable name="row-pos" select="position()" as="xs:integer"/>
          <xsl:variable name="fields" select="m:row-fields(.)" as="xs:string*"/>
          <xsl:variable name="line-number" select="xs:integer(@number)" as="xs:integer"/>
          <xsl:variable name="prev-fields" select="if ($row-pos gt 1) then m:row-fields($rows[$row-pos - 1]) else ()" as="xs:string*"/>
          <xsl:call-template name="m:row-checks">
            <xsl:with-param name="fields" select="$fields"/>
            <xsl:with-param name="headers" select="$headers"/>
            <xsl:with-param name="prev-fields" select="$prev-fields"/>
            <xsl:with-param name="line-number" select="$line-number"/>
          </xsl:call-template>
        </xsl:for-each>
        <issue severity="info" id="NAT-PRV-001" row="file">Importing this sheet a second time adds a second set of archival objects; ArchivesSpace does not match them against the first. Remove the earlier import, or load this into a different resource.</issue>
        <xsl:if test="count(distinct-values(for $row in $rows return m:field(m:row-fields($row), $headers, 'res_uri'))[. != '']) gt 1">
          <issue severity="error" id="NAT-SYS-002" row="file">The rows point at more than one ArchivesSpace resource. One sheet loads into one resource, so res_uri needs the same value on every row.</issue>
        </xsl:if>
      </xsl:if>
    </xsl:variable>
    <validation-report
      source="{m:csv-uri(.)}"
      vocabulary-version="{$m:native-vocabularies?version}"
      vocabulary-captured-at="{$m:native-vocabularies?captured_at}"
      row-count="{if (empty($file-issues)) then count($rows) else 0}"
      error-count="{count($issues[@severity = 'error'])}"
      warning-count="{count($issues[@severity = 'warning'])}"
      info-count="{count($issues[@severity = 'info'])}">
      <!-- A spreadsheet opened directly has no title of its own. -->
      <xsl:if test="normalize-space(string(@title)) != ''">
        <xsl:attribute name="title" select="normalize-space(string(@title))"/>
      </xsl:if>
      <xsl:copy-of select="$issues"/>
    </validation-report>
  </xsl:template>

  <xsl:template name="m:row-checks">
    <xsl:param name="fields" as="xs:string*"/>
    <xsl:param name="headers" as="xs:string*"/>
    <xsl:param name="prev-fields" as="xs:string*"/>
    <xsl:param name="line-number" as="xs:integer"/>

    <xsl:variable name="ead" select="m:field($fields, $headers, 'ead')" as="xs:string"/>
    <xsl:variable name="res-uri" select="m:field($fields, $headers, 'res_uri')" as="xs:string"/>
    <xsl:variable name="hierarchy" select="m:field($fields, $headers, 'hierarchy')" as="xs:string"/>
    <xsl:variable name="prev-hierarchy" select="m:field($prev-fields, $headers, 'hierarchy')" as="xs:string"/>
    <xsl:variable name="level" select="m:field($fields, $headers, 'level')" as="xs:string"/>
    <xsl:variable name="title" select="m:field($fields, $headers, 'title')" as="xs:string"/>
    <xsl:variable name="begin" select="m:field($fields, $headers, 'begin')" as="xs:string"/>
    <xsl:variable name="end" select="m:field($fields, $headers, 'end')" as="xs:string"/>
    <xsl:variable name="begin2" select="m:field($fields, $headers, 'begin_2')" as="xs:string"/>
    <xsl:variable name="end2" select="m:field($fields, $headers, 'end_2')" as="xs:string"/>
    <xsl:variable name="expression2" select="m:field($fields, $headers, 'expression_2')" as="xs:string"/>
    <xsl:variable name="expression" select="m:field($fields, $headers, 'expression')" as="xs:string"/>
    <xsl:variable name="type1" select="m:field($fields, $headers, 'type_1')" as="xs:string"/>
    <xsl:variable name="indicator1" select="m:field($fields, $headers, 'indicator_1')" as="xs:string"/>
    <xsl:variable name="instance-type1" select="m:field($fields, $headers, 'cont_instance_type')" as="xs:string"/>
    <xsl:variable name="instance-type2" select="m:field($fields, $headers, 'cont_instance_type_2')" as="xs:string"/>
    <xsl:variable name="first-container-values" select="for $name in ('type_1', 'indicator_1', 'barcode', 'type_2', 'indicator_2', 'type_3', 'indicator_3') return m:field($fields, $headers, $name)" as="xs:string*"/>
    <xsl:variable name="second-container-values" select="for $name in ('type_1_2', 'indicator_1_2', 'barcode_2', 'type_2_2', 'indicator_2_2', 'type_3_2', 'indicator_3_2') return m:field($fields, $headers, $name)" as="xs:string*"/>
    <xsl:variable name="type2" select="m:field($fields, $headers, 'type_2')" as="xs:string"/>
    <xsl:variable name="indicator2" select="m:field($fields, $headers, 'indicator_2')" as="xs:string"/>
    <xsl:variable name="type3" select="m:field($fields, $headers, 'type_3')" as="xs:string"/>
    <xsl:variable name="indicator3" select="m:field($fields, $headers, 'indicator_3')" as="xs:string"/>
    <xsl:variable name="type1-second" select="m:field($fields, $headers, 'type_1_2')" as="xs:string"/>
    <xsl:variable name="indicator1-second" select="m:field($fields, $headers, 'indicator_1_2')" as="xs:string"/>
    <xsl:variable name="type2-second" select="m:field($fields, $headers, 'type_2_2')" as="xs:string"/>
    <xsl:variable name="indicator2-second" select="m:field($fields, $headers, 'indicator_2_2')" as="xs:string"/>
    <xsl:variable name="type3-second" select="m:field($fields, $headers, 'type_3_2')" as="xs:string"/>
    <xsl:variable name="indicator3-second" select="m:field($fields, $headers, 'indicator_3_2')" as="xs:string"/>
    <xsl:variable name="number" select="m:field($fields, $headers, 'number')" as="xs:string"/>
    <xsl:variable name="extent-type" select="m:field($fields, $headers, 'extent_type')" as="xs:string"/>
    <xsl:variable name="number2" select="m:field($fields, $headers, 'number_2')" as="xs:string"/>
    <xsl:variable name="extent-type2" select="m:field($fields, $headers, 'extent_type_2')" as="xs:string"/>

    <xsl:if test="$ead = '' and $res-uri = ''">
      <issue severity="error" id="NAT-SYS-001" row="{$line-number}">This row does not say which resource it belongs to. Fill in either ead or res_uri; whichever you have is enough.</issue>
    </xsl:if>
    <xsl:if test="not($hierarchy castable as xs:integer) or xs:integer($hierarchy) lt 1">
      <issue severity="error" id="NAT-STR-001" row="{$line-number}">hierarchy needs a whole number of 1 or more. Placement also depends on the selected loading location.</issue>
    </xsl:if>
    <xsl:if test="$hierarchy castable as xs:integer and $prev-hierarchy castable as xs:integer and xs:integer($hierarchy) gt xs:integer($prev-hierarchy) + 1">
      <issue severity="error" id="NAT-STR-002" row="{$line-number}">This row is more than one level below the row above it. Add the parent row in between, or lower this row's hierarchy number.</issue>
    </xsl:if>
    <xsl:if test="$level = ''">
      <issue severity="error" id="NAT-SYS-003" row="{$line-number}">This row has no level. Enter a description level from the Yale vocabulary, such as series or file.</issue>
    </xsl:if>
    <xsl:if test="$level != '' and not(m:native-vocabulary-accepts('archival_record_level', $level))">
      <issue severity="error" id="NAT-SYS-004" row="{$line-number}">level is absent from the Yale TEST vocabulary snapshot (2026-11-17). Use a recorded code or display label, such as series or Series; confirm the intended load in ArchivesSpace.</issue>
    </xsl:if>
    <xsl:if test="$title = '' and $expression = '' and $begin = ''">
      <issue severity="error" id="NAT-SYS-005" row="{$line-number}">This row has neither a title nor a date, so there would be nothing to show for it. Give it one or the other.</issue>
    </xsl:if>
    <xsl:if test="$indicator1 != '' and $type1 = ''">
      <issue severity="error" id="NAT-STR-020" row="{$line-number}">indicator_1 has a value but type_1 is empty. Enter the container type explicitly; the importer's Box default is not applied here.</issue>
    </xsl:if>
    <xsl:if test="$type1 != '' and $indicator1 = ''">
      <issue severity="error" id="NAT-STR-021" row="{$line-number}">type_1 has a value but indicator_1 is empty. Give the container its number.</issue>
    </xsl:if>
    <xsl:if test="($type2 != '' or $indicator2 != '') and ($type1 = '' or $indicator1 = '')">
      <issue severity="error" id="NAT-STR-022" row="{$line-number}">There is child container information here but the top container is incomplete. Fill in both type_1 and indicator_1 first.</issue>
    </xsl:if>
    <xsl:if test="$indicator2 != '' and $type2 = ''">
      <issue severity="error" id="NAT-STR-023" row="{$line-number}">indicator_2 has a value but type_2 is empty. Specify the child container type, usually Folder.</issue>
    </xsl:if>
    <xsl:if test="$type2 != '' and $indicator2 = ''">
      <issue severity="error" id="NAT-STR-026" row="{$line-number}">type_2 has a value but indicator_2 is empty. Give the child container its indicator.</issue>
    </xsl:if>
    <xsl:if test="($type3 != '' or $indicator3 != '') and ($type2 = '' or $indicator2 = '')">
      <issue severity="error" id="NAT-STR-032" row="{$line-number}">A grandchild container needs a complete child container first.</issue>
    </xsl:if>
    <xsl:if test="($type3 = '') != ($indicator3 = '')">
      <issue severity="error" id="NAT-STR-033" row="{$line-number}">type_3 and indicator_3 must be supplied together.</issue>
    </xsl:if>
    <xsl:if test="$indicator1-second != '' and $type1-second = ''">
      <issue severity="error" id="NAT-STR-027" row="{$line-number}">indicator_1_2 has a value but type_1_2 is empty. Name the second top container type.</issue>
    </xsl:if>
    <xsl:if test="$type1-second != '' and $indicator1-second = ''">
      <issue severity="error" id="NAT-STR-028" row="{$line-number}">type_1_2 has a value but indicator_1_2 is empty. Give the second top container its indicator.</issue>
    </xsl:if>
    <xsl:if test="($type2-second != '' or $indicator2-second != '') and ($type1-second = '' or $indicator1-second = '')">
      <issue severity="error" id="NAT-STR-029" row="{$line-number}">A second child container needs a complete second top container first.</issue>
    </xsl:if>
    <xsl:if test="$indicator2-second != '' and $type2-second = ''">
      <issue severity="error" id="NAT-STR-030" row="{$line-number}">indicator_2_2 has a value but type_2_2 is empty. Name the second child container type.</issue>
    </xsl:if>
    <xsl:if test="$type2-second != '' and $indicator2-second = ''">
      <issue severity="error" id="NAT-STR-031" row="{$line-number}">type_2_2 has a value but indicator_2_2 is empty. Give the second child container its indicator.</issue>
    </xsl:if>
    <xsl:if test="($type3-second != '' or $indicator3-second != '') and ($type2-second = '' or $indicator2-second = '')">
      <issue severity="error" id="NAT-STR-034" row="{$line-number}">A second grandchild container needs a complete second child container first.</issue>
    </xsl:if>
    <xsl:if test="($type3-second = '') != ($indicator3-second = '')">
      <issue severity="error" id="NAT-STR-035" row="{$line-number}">type_3_2 and indicator_3_2 must be supplied together.</issue>
    </xsl:if>
    <xsl:if test="exists($first-container-values[. != '']) and $instance-type1 = ''">
      <issue severity="error" id="NAT-STR-024" row="{$line-number}">This row supplies a container but cont_instance_type is empty. Give the container instance its type.</issue>
    </xsl:if>
    <xsl:if test="exists($second-container-values[. != '']) and $instance-type2 = ''">
      <issue severity="error" id="NAT-STR-025" row="{$line-number}">This row supplies a second container but cont_instance_type_2 is empty. Give the second container instance its type.</issue>
    </xsl:if>
    <xsl:if test="$type1 != '' and not(m:native-vocabulary-accepts('container_type', $type1))">
      <issue severity="error" id="NAT-SYS-020" row="{$line-number}">type_1 is absent from the Yale TEST vocabulary snapshot (2026-11-17). Use a recorded code or display label and confirm the intended load in ArchivesSpace.</issue>
    </xsl:if>
    <xsl:if test="$type2 != '' and not(m:native-vocabulary-accepts('container_type', $type2))">
      <issue severity="error" id="NAT-SYS-021" row="{$line-number}">type_2 is absent from the Yale TEST vocabulary snapshot (2026-11-17). Use a recorded code or display label and confirm the intended load in ArchivesSpace.</issue>
    </xsl:if>
    <xsl:if test="$type1-second != '' and not(m:native-vocabulary-accepts('container_type', $type1-second))">
      <issue severity="error" id="NAT-SYS-022" row="{$line-number}">type_1_2 is absent from the Yale TEST vocabulary snapshot (2026-11-17). Use a recorded code or display label and confirm the intended load in ArchivesSpace.</issue>
    </xsl:if>
    <xsl:if test="$type2-second != '' and not(m:native-vocabulary-accepts('container_type', $type2-second))">
      <issue severity="error" id="NAT-SYS-023" row="{$line-number}">type_2_2 is absent from the Yale TEST vocabulary snapshot (2026-11-17). Use a recorded code or display label and confirm the intended load in ArchivesSpace.</issue>
    </xsl:if>
    <xsl:if test="not(m:valid-date-token($begin)) or not(m:valid-date-token($end)) or not(m:valid-date-token($begin2)) or not(m:valid-date-token($end2))">
      <issue severity="error" id="NAT-SEM-010" row="{$line-number}">A date on this row is not in a form ArchivesSpace can read. Use YYYY, YYYY-MM or YYYY-MM-DD, and check the month and day are real.</issue>
    </xsl:if>
    <xsl:if test="$begin != '' and $end != '' and m:valid-date-token($begin) and m:valid-date-token($end) and xs:date(m:date-floor($begin)) gt xs:date(m:date-ceiling($end))">
      <issue severity="error" id="NAT-SEM-011" row="{$line-number}">The begin date falls after the end date. Check whether the two have been swapped.</issue>
    </xsl:if>
    <xsl:if test="$begin2 != '' and $end2 != '' and m:valid-date-token($begin2) and m:valid-date-token($end2) and xs:date(m:date-floor($begin2)) gt xs:date(m:date-ceiling($end2))">
      <issue severity="error" id="NAT-SEM-012" row="{$line-number}">The second begin date falls after the second end date.</issue>
    </xsl:if>
    <xsl:if test="($begin != '' or $end != '' or $expression != '') and m:field($fields, $headers, 'date_type') = ''">
      <issue severity="error" id="NAT-SYS-030" row="{$line-number}">There are date values on this row but date_type is empty. Say what kind of date it is, usually inclusive or bulk.</issue>
    </xsl:if>
    <xsl:if test="($begin2 != '' or $end2 != '' or $expression2 != '') and m:field($fields, $headers, 'date_type_2') = ''">
      <issue severity="error" id="NAT-SYS-031" row="{$line-number}">There are second-date values on this row but date_type_2 is empty. Use inclusive or bulk as appropriate.</issue>
    </xsl:if>
    <xsl:for-each select="('date_type', 'date_type_2', 'dates_label', 'dates_label_2')">
      <xsl:variable name="column" select="."/>
      <xsl:variable name="value" select="m:field($fields, $headers, $column)"/>
      <xsl:variable name="key" select="if (starts-with($column, 'date_type')) then 'date_type' else 'date_label'"/>
      <xsl:if test="$value != '' and not(m:native-vocabulary-accepts($key, $value))">
        <issue severity="error" id="{concat('NAT-SYS-', format-integer(31 + position(), '000'))}" row="{$line-number}">
          <xsl:value-of select="concat($column, ' is absent from the Yale TEST vocabulary snapshot (2026-11-17). Use a recorded code or display label; ArchivesSpace reports and omits dates with unrecognized values.')"/>
        </issue>
      </xsl:if>
    </xsl:for-each>
    <xsl:if test="($number != '' and $extent-type = '') or ($number = '' and $extent-type != '')">
      <issue severity="error" id="NAT-SYS-040" row="{$line-number}">number and extent_type go together. Fill in the missing one, or clear both.</issue>
    </xsl:if>
    <xsl:if test="($number2 != '' and $extent-type2 = '') or ($number2 = '' and $extent-type2 != '')">
      <issue severity="error" id="NAT-SYS-041" row="{$line-number}">number_2 and extent_type_2 go together. Fill in the missing one, or clear both.</issue>
    </xsl:if>
    <xsl:for-each select="distinct-values($headers[starts-with(., 'n_')])">
      <xsl:variable name="note" select="m:field($fields, $headers, .)" as="xs:string"/>
      <xsl:variable name="publish-field" select="concat('p_', substring(., 3))" as="xs:string"/>
      <xsl:variable name="publish" select="m:field($fields, $headers, $publish-field)" as="xs:string"/>
      <!-- The 3.3.1 loader inherits on blank and publishes only on 1. Legacy false and no already mean unpublished. -->
      <xsl:if test="$note != '' and not(lower-case($publish) = ('', '0', '1', 'false', 'no'))">
        <issue severity="warning" id="NAT-PRES-005" row="{$line-number}" field="{$publish-field}">
          <xsl:value-of select="concat($publish-field, ' contains “', $publish, '”. ArchivesSpace 3.3.1 treats this value as unpublished. Enter 1 to publish or 0 to keep the note unpublished. Leave it blank to inherit the archival object’s setting.')"/>
        </issue>
      </xsl:if>
    </xsl:for-each>
  </xsl:template>
</xsl:stylesheet>
