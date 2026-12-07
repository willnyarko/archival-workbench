<?xml version="1.0" encoding="UTF-8"?>
<!-- Read native CSV into a canonical record. A component belongs to the
     nearest preceding row one level up; source rows and repository codes persist. -->
<xsl:stylesheet version="3.0"
  xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:csv="urn:yale:csv:1"
  xmlns:car="urn:yale:canonical-archival-record:1"
  xmlns:m="urn:yale:bulk-import-workflow:local"
  exclude-result-prefixes="xs csv car m">

  <xsl:include href="../lib/csv.xsl"/>

  <xsl:variable name="m:native-repositories" as="map(*)*"
    select="json-doc(resolve-uri('../../vocabularies/repositories.json', static-base-uri()))?repositories?*"/>

  <xsl:function name="m:native-row-value" as="xs:string">
    <xsl:param name="row" as="element(csv:record)?"/>
    <xsl:param name="headers" as="xs:string*"/>
    <xsl:param name="field" as="xs:string"/>
    <xsl:sequence select="normalize-space(m:csv-row-value($row, $field, $headers))"/>
  </xsl:function>

  <xsl:function name="m:native-hierarchy" as="xs:integer">
    <xsl:param name="row" as="element(csv:record)"/>
    <xsl:param name="headers" as="xs:string*"/>
    <xsl:variable name="value" select="m:native-row-value($row, $headers, 'hierarchy')"/>
    <xsl:sequence select="if ($value castable as xs:integer) then xs:integer($value) else -1"/>
  </xsl:function>

  <xsl:function name="m:native-repository-code" as="xs:string">
    <xsl:param name="resource-uri" as="xs:string"/>
    <xsl:sequence select="
      if (matches($resource-uri, '/repositories/\d+'))
      then replace($resource-uri, '^.*/repositories/(\d+).*$', '$1')
      else ''"/>
  </xsl:function>

  <xsl:function name="m:native-repository-name" as="xs:string">
    <xsl:param name="code" as="xs:string"/>
    <xsl:sequence select="string(($m:native-repositories[string(?number) = $code]?long, '')[1])"/>
  </xsl:function>

  <xsl:function name="m:native-date-normal" as="xs:string">
    <xsl:param name="row" as="element(csv:record)"/>
    <xsl:param name="headers" as="xs:string*"/>
    <xsl:param name="suffix" as="xs:string"/>
    <xsl:variable name="begin" select="m:native-row-value($row, $headers, concat('begin', $suffix))"/>
    <xsl:variable name="end" select="m:native-row-value($row, $headers, concat('end', $suffix))"/>
    <xsl:sequence select="
      if ($begin != '' and $end != '' and $end != $begin) then concat($begin, '/', $end)
      else if ($begin != '') then $begin
      else $end"/>
  </xsl:function>

  <xsl:function name="m:native-date-display" as="xs:string">
    <xsl:param name="row" as="element(csv:record)"/>
    <xsl:param name="headers" as="xs:string*"/>
    <xsl:param name="suffix" as="xs:string"/>
    <xsl:variable name="expression" select="m:native-row-value($row, $headers, concat('expression', $suffix))"/>
    <xsl:variable name="begin" select="m:native-row-value($row, $headers, concat('begin', $suffix))"/>
    <xsl:variable name="end" select="m:native-row-value($row, $headers, concat('end', $suffix))"/>
    <xsl:sequence select="
      if ($expression != '') then $expression
      else if ($begin != '' and $end != '' and $end != $begin) then concat($begin, '-', $end)
      else if ($begin != '') then $begin
      else $end"/>
  </xsl:function>

  <xsl:function name="m:native-level" as="xs:string">
    <xsl:param name="row" as="element(csv:record)"/>
    <xsl:param name="headers" as="xs:string*"/>
    <xsl:variable name="level" select="lower-case(m:native-row-value($row, $headers, 'level'))"/>
    <xsl:sequence select="if ($level != '') then $level else 'file'"/>
  </xsl:function>

  <xsl:function name="m:native-container-type" as="xs:string">
    <xsl:param name="value" as="xs:string"/>
    <xsl:sequence select="lower-case(normalize-space($value))"/>
  </xsl:function>

  <xsl:function name="m:native-note-type" as="xs:string">
    <xsl:param name="field" as="xs:string"/>
    <xsl:sequence select="
      if ($field = 'n_scopecontent') then 'scopecontent'
      else if ($field = 'n_accessrestrict') then 'accessrestrict'
      else if ($field = 'n_userestrict') then 'userestrict'
      else if ($field = 'n_physdesc') then 'phystech'
      else if ($field = 'n_bioghist') then 'bioghist'
      else if ($field = 'n_arrangement') then 'arrangement'
      else if ($field = 'n_odd') then 'odd'
      else if ($field = 'n_acqinfo') then 'acqinfo'
      else if ($field = 'n_prefercite') then 'prefercite'
      else if ($field = 'n_processinfo') then 'processinfo'
      else replace(substring-after($field, 'n_'), '_', '')"/>
  </xsl:function>

  <xsl:template name="m:native-importer-csv-to-canonical" as="element(car:record)">
    <xsl:param name="driver" as="element(native-importer-csv)"/>
    <xsl:param name="collection-id" as="xs:string" select="'TEMP'"/>
    <xsl:param name="collection-title" as="xs:string" select="'Collection Title'"/>
    <xsl:param name="source-name" as="xs:string" select="string($driver/@href)"/>
    <xsl:param name="transform-version" as="xs:string" select="'native-importer-csv-shared-0.1'"/>
    <xsl:param name="generated-at" as="xs:string" select="''"/>
    <xsl:param name="for-marc" as="xs:boolean" select="false()"/>

    <xsl:variable name="table" select="m:parse-csv-uri(m:csv-uri($driver))" as="element(csv:table)"/>
    <xsl:variable name="headers" select="m:csv-headers($table)" as="xs:string*"/>
    <xsl:variable name="rows" select="$table/csv:record[position() gt 2][csv:field[normalize-space(.) != '']]" as="element(csv:record)*"/>
    <xsl:variable name="collection-ids" select="distinct-values($rows ! m:native-row-value(., $headers, 'collection_id'))[. != '']"/>
    <xsl:variable name="ead-ids" select="distinct-values($rows ! m:native-row-value(., $headers, 'ead'))[. != '']"/>
    <xsl:variable name="resource-uris" select="distinct-values($rows ! m:native-row-value(., $headers, 'res_uri'))[. != '']"/>
    <xsl:if test="$for-marc and (count($collection-ids) gt 1 or count($ead-ids) gt 1 or count($resource-uris) gt 1)">
      <xsl:message terminate="yes">The sheet identifies more than one Resource. Generate each collection's MARC draft from its own rows.</xsl:message>
    </xsl:if>
    <xsl:variable name="call-number" select="((($collection-id, $driver/@collection-id) ! normalize-space(.))[. != '' and . != 'TEMP'], $collection-ids)[1]"/>
    <xsl:variable name="title" select="(($collection-title, $driver/@title, $driver/@collection-title) ! normalize-space(.))[. != '' and . != 'Collection Title'][1]"/>
    <xsl:variable name="display-id" select="($call-number, $ead-ids, 'TEMP')[1]"/>
    <xsl:if test="$for-marc and empty(($call-number, $ead-ids, $title))">
      <xsl:message terminate="yes">The sheet supplies no collection identifier, EAD ID or collection title for a MARC draft. Open the Resource EAD.</xsl:message>
    </xsl:if>
    <xsl:variable name="generated" select="if ($generated-at != '') then $generated-at else string(current-dateTime())"/>

    <car:record schema-version="1" generated-at="{$generated}">
      <car:provenance>
        <car:source kind="native-importer-csv" uri="{$source-name}"/>
        <car:generator name="native-importer-csv-to-canonical" version="{$transform-version}"/>
      </car:provenance>
      <car:resource>
        <car:identifier kind="local" primary="true"><xsl:value-of select="$display-id"/></car:identifier>
        <xsl:for-each select="$call-number"><car:identifier kind="call-number"><xsl:value-of select="."/></car:identifier></xsl:for-each>
        <xsl:for-each select="$ead-ids[1]"><car:identifier kind="ead-id"><xsl:value-of select="."/></car:identifier></xsl:for-each>
        <xsl:for-each select="$resource-uris[1]"><car:identifier kind="aspace-resource-uri"><xsl:value-of select="."/></car:identifier></xsl:for-each>
        <car:title kind="{if ($title) then 'primary' else 'display'}"><xsl:value-of select="($title,$display-id)[1]"/></car:title>
        <xsl:if test="exists($resource-uris)">
          <xsl:variable name="repo-code" select="m:native-repository-code($resource-uris[1])"/>
          <car:repository code="{$repo-code}">
            <xsl:value-of select="m:native-repository-name($repo-code)"/>
          </car:repository>
        </xsl:if>
        <car:date type="inclusive">
          <car:display>undated</car:display>
        </car:date>
        <car:extent kind="spaceoccupied">
          <car:quantity>0</car:quantity>
          <car:unit>linear_feet</car:unit>
          <car:display>0 linear feet</car:display>
        </car:extent>
        <car:language code="eng" script="Latn">English</car:language>
        <!-- A sheet loaded at an existing component can start with its children (2)
             before adding its siblings (1). Both sets have parents outside the sheet. -->
        <xsl:variable name="siblings" select="$rows[m:native-hierarchy(., $headers) = 1]"/>
        <xsl:variable name="leading-branch" select="if ($siblings) then $rows[. &lt;&lt; $siblings[1]] else $rows"/>
        <xsl:for-each select="$leading-branch[m:native-hierarchy(., $headers) = 2], $siblings">
          <xsl:call-template name="m:native-component">
            <xsl:with-param name="row" select="."/>
            <xsl:with-param name="rows" select="$rows"/>
            <xsl:with-param name="headers" select="$headers"/>
          </xsl:call-template>
        </xsl:for-each>
      </car:resource>
    </car:record>
  </xsl:template>

  <xsl:template name="m:native-component" as="element(car:component)">
    <xsl:param name="row" as="element(csv:record)"/>
    <xsl:param name="rows" as="element(csv:record)*"/>
    <xsl:param name="headers" as="xs:string*"/>
    <xsl:variable name="hierarchy" select="m:native-hierarchy($row, $headers)" as="xs:integer"/>
    <xsl:variable name="level" select="m:native-level($row, $headers)" as="xs:string"/>
    <xsl:variable name="boundary" select="$row/following-sibling::csv:record[(. intersect $rows) and m:native-hierarchy(., $headers) gt 0 and m:native-hierarchy(., $headers) le $hierarchy][1]" as="element(csv:record)?"/>
    <xsl:variable name="scope" select="$row/following-sibling::csv:record[(. intersect $rows) and (empty($boundary) or . &lt;&lt; $boundary)]" as="element(csv:record)*"/>
    <car:component level="{if ($level = ('series', 'subseries', 'file', 'item')) then $level else 'otherlevel'}" source-row="{xs:integer($row/@number)}">
      <xsl:if test="m:native-row-value($row, $headers, 'restrictions_flag') = '1'">
        <xsl:attribute name="restrictions-apply">true</xsl:attribute>
      </xsl:if>
      <xsl:if test="not($level = ('series', 'subseries', 'file', 'item'))">
        <xsl:attribute name="otherlevel" select="$level"/>
      </xsl:if>
      <xsl:if test="m:native-row-value($row, $headers, 'unit_id') != ''">
        <car:identifier kind="unitid"><xsl:value-of select="m:native-row-value($row, $headers, 'unit_id')"/></car:identifier>
      </xsl:if>
      <car:title kind="primary">
        <xsl:value-of select="if (m:native-row-value($row, $headers, 'title') != '') then m:native-row-value($row, $headers, 'title') else '[untitled component]'"/>
      </car:title>
      <xsl:call-template name="m:native-dates">
        <xsl:with-param name="row" select="$row"/>
        <xsl:with-param name="headers" select="$headers"/>
      </xsl:call-template>
      <xsl:call-template name="m:native-extent">
        <xsl:with-param name="row" select="$row"/>
        <xsl:with-param name="headers" select="$headers"/>
      </xsl:call-template>
      <xsl:call-template name="m:native-containers">
        <xsl:with-param name="row" select="$row"/>
        <xsl:with-param name="headers" select="$headers"/>
      </xsl:call-template>
      <xsl:call-template name="m:native-notes">
        <xsl:with-param name="row" select="$row"/>
        <xsl:with-param name="headers" select="$headers"/>
      </xsl:call-template>
      <xsl:for-each select="$scope[m:native-hierarchy(., $headers) = $hierarchy + 1]">
        <xsl:call-template name="m:native-component">
          <xsl:with-param name="row" select="."/>
          <xsl:with-param name="rows" select="$scope"/>
          <xsl:with-param name="headers" select="$headers"/>
        </xsl:call-template>
      </xsl:for-each>
    </car:component>
  </xsl:template>

  <xsl:template name="m:native-dates">
    <xsl:param name="row" as="element(csv:record)"/>
    <xsl:param name="headers" as="xs:string*"/>
    <xsl:for-each select="('', '_2')">
      <xsl:variable name="suffix" select="." as="xs:string"/>
      <xsl:variable name="display" select="m:native-date-display($row, $headers, $suffix)"/>
      <xsl:variable name="normal" select="m:native-date-normal($row, $headers, $suffix)"/>
      <xsl:variable name="date-type" select="lower-case(m:native-row-value($row, $headers, concat('date_type', $suffix)))"/>
      <xsl:if test="$display != '' or $normal != ''">
        <car:date type="{if ($date-type != '') then $date-type else 'inclusive'}">
          <xsl:if test="$normal != ''">
            <xsl:attribute name="normal" select="$normal"/>
          </xsl:if>
          <xsl:if test="m:native-row-value($row, $headers, concat('dates_label', $suffix)) != ''">
            <xsl:attribute name="label" select="m:native-row-value($row, $headers, concat('dates_label', $suffix))"/>
          </xsl:if>
          <car:display><xsl:value-of select="if ($display != '') then $display else replace($normal, '/', '-')"/></car:display>
        </car:date>
      </xsl:if>
    </xsl:for-each>
  </xsl:template>

  <xsl:template name="m:native-extent">
    <xsl:param name="row" as="element(csv:record)"/>
    <xsl:param name="headers" as="xs:string*"/>
    <xsl:for-each select="('', '_2')">
      <xsl:variable name="suffix" select="." as="xs:string"/>
      <xsl:variable name="quantity" select="m:native-row-value($row, $headers, concat('number', $suffix))"/>
      <xsl:variable name="unit" select="m:native-row-value($row, $headers, concat('extent_type', $suffix))"/>
      <xsl:if test="$quantity != '' and $unit != ''">
        <car:extent kind="spaceoccupied">
          <car:quantity><xsl:value-of select="$quantity"/></car:quantity>
          <car:unit><xsl:value-of select="$unit"/></car:unit>
          <car:display><xsl:value-of select="concat($quantity, ' ', $unit)"/></car:display>
        </car:extent>
      </xsl:if>
    </xsl:for-each>
  </xsl:template>

  <xsl:template name="m:native-containers">
    <xsl:param name="row" as="element(csv:record)"/>
    <xsl:param name="headers" as="xs:string*"/>
    <xsl:for-each select="('', '_2')">
      <xsl:variable name="suffix" select="." as="xs:string"/>
      <xsl:variable name="top-type" select="m:native-container-type(m:native-row-value($row, $headers, concat('type_1', $suffix)))"/>
      <xsl:variable name="top-value" select="m:native-row-value($row, $headers, concat('indicator_1', $suffix))"/>
      <xsl:variable name="child-type" select="m:native-container-type(m:native-row-value($row, $headers, concat('type_2', $suffix)))"/>
      <xsl:variable name="child-value" select="m:native-row-value($row, $headers, concat('indicator_2', $suffix))"/>
      <xsl:variable name="third-type" select="m:native-container-type(m:native-row-value($row, $headers, concat('type_3', $suffix)))"/>
      <xsl:variable name="third-value" select="m:native-row-value($row, $headers, concat('indicator_3', $suffix))"/>
      <xsl:if test="$top-value != ''">
        <car:container kind="top" type="{if ($top-type != '') then $top-type else 'box'}">
          <xsl:if test="m:native-row-value($row, $headers, concat('barcode', $suffix)) != ''">
            <xsl:attribute name="barcode" select="m:native-row-value($row, $headers, concat('barcode', $suffix))"/>
          </xsl:if>
          <xsl:value-of select="$top-value"/>
        </car:container>
        <xsl:if test="$child-value != ''">
          <car:container kind="child" type="{if ($child-type != '') then $child-type else 'folder'}"><xsl:value-of select="$child-value"/></car:container>
        </xsl:if>
        <xsl:if test="$third-value != ''">
          <car:container kind="third" type="{if ($third-type != '') then $third-type else 'item'}"><xsl:value-of select="$third-value"/></car:container>
        </xsl:if>
      </xsl:if>
    </xsl:for-each>
  </xsl:template>

  <xsl:template name="m:native-notes">
    <xsl:param name="row" as="element(csv:record)"/>
    <xsl:param name="headers" as="xs:string*"/>
    <xsl:for-each select="(
      'n_scopecontent',
      'n_accessrestrict',
      'n_userestrict',
      'n_physdesc',
      'n_bioghist',
      'n_arrangement',
      'n_odd',
      'n_acqinfo',
      'n_prefercite',
      'n_processinfo'
    )">
      <xsl:variable name="field" select="." as="xs:string"/>
      <xsl:variable name="text" select="m:native-row-value($row, $headers, $field)"/>
      <xsl:if test="$text != ''">
        <car:note type="{m:native-note-type($field)}">
          <car:p><xsl:value-of select="$text"/></car:p>
        </car:note>
      </xsl:if>
    </xsl:for-each>
  </xsl:template>
</xsl:stylesheet>
