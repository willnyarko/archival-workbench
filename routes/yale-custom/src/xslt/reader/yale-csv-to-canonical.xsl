<?xml version="1.0" encoding="UTF-8"?>
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:map="http://www.w3.org/2005/xpath-functions/map"
  xmlns:car="urn:yale:canonical-archival-record:1" xmlns:m="urn:yale:bulk-import-workflow:local" exclude-result-prefixes="#all">
  <xsl:include href="../lib/csv.xsl"/>
  <xsl:include href="../lib/yale-csv-contract.xsl"/>

  <xsl:variable name="m:collection-fields" select="$m:fields[@scope='collection' or @once='true']"/>
  <xsl:variable name="m:defaults" select="$m:settings?placeholders"/>
  <xsl:function name="m:title" as="element(car:title)">
    <xsl:param name="s" as="xs:string"/>
    <car:title kind="primary"><xsl:analyze-string select="$s" regex="&lt;title&gt;([^&lt;&gt;]+)&lt;/title&gt;" flags="i">
      <xsl:matching-substring><car:inline type="title"><xsl:value-of select="regex-group(1)"/></car:inline></xsl:matching-substring>
      <xsl:non-matching-substring><xsl:value-of select="."/></xsl:non-matching-substring>
    </xsl:analyze-string></car:title>
  </xsl:function>
  <xsl:function name="m:endpoint" as="xs:string">
    <xsl:param name="v" as="map(*)"/><xsl:param name="end" as="xs:string"/>
    <xsl:sequence select="string-join(for $part in ('year','month','day') return
      $v($part || '_' || $end) ! format-integer(xs:integer(.),if ($part='year') then '0000' else '00'), '-')"/>
  </xsl:function>
  <xsl:function name="m:date" as="element(car:date)?">
    <xsl:param name="v" as="map(*)"/><xsl:param name="n" as="xs:integer"/>
    <xsl:variable name="begin" select="m:endpoint($v,'begin')"/>
    <xsl:variable name="end" select="m:endpoint($v,'end')"/>
    <xsl:variable name="normal" select="string-join(($begin, $end[. != '' and . != $begin]),'/')"/>
    <xsl:if test="$v?date_expr or $begin != ''">
      <car:date type="{($v?date_type, 'inclusive')[1]}" display-source="{if ($v?date_expr) then 'expression' else 'structured'}" source-row="{$n}">
        <xsl:if test="$normal != ''"><xsl:attribute name="normal" select="$normal"/></xsl:if>
        <car:display><xsl:value-of select="($v?date_expr, m:date-display($normal))[1]"/></car:display>
      </car:date>
    </xsl:if>
  </xsl:function>
  <xsl:function name="m:extent" as="element(car:extent)">
    <xsl:param name="number" as="xs:string"/><xsl:param name="unit" as="xs:string"/>
    <car:extent kind="spaceoccupied"><car:quantity><xsl:value-of select="$number"/></car:quantity>
      <car:unit><xsl:value-of select="$unit"/></car:unit><car:display><xsl:value-of select="$number || ' ' || $unit"/></car:display>
    </car:extent>
  </xsl:function>
  <xsl:function name="m:notes" as="element(car:note)*">
    <xsl:param name="v" as="map(*)"/><xsl:param name="scope" as="xs:string"/>
    <xsl:for-each select="$m:fields[@scope=$scope][@note][map:contains($v,string(@code))]">
      <car:note type="{@note}"><xsl:for-each select="tokenize($v(string(@code)), '\n\s*\n')">
        <car:p><xsl:value-of select="."/></car:p>
      </xsl:for-each></car:note>
    </xsl:for-each>
  </xsl:function>
  <xsl:function name="m:access" as="element(car:controlaccess)?">
    <xsl:param name="items" as="map(*)*"/>
    <xsl:if test="exists($items)"><car:controlaccess><xsl:sequence select="m:points($items,false())"/></car:controlaccess></xsl:if>
  </xsl:function>
  <xsl:function name="m:containers" as="element(car:container)*">
    <xsl:param name="row" as="map(*)"/>
    <xsl:variable name="v" select="$row?v"/>
    <xsl:variable name="items" select="$row?details?container_details?*"/>
    <xsl:for-each select="($items, for $k in ('top','child')[not(. = $items?primary)] return map{'primary':$k})">
      <xsl:variable name="item" select="."/><xsl:variable name="role" select="string(?primary)"/>
      <xsl:variable name="indicator" select="if ($role) then $v($role || '_ind') else ?indicator"/>
      <xsl:if test="$indicator">
        <car:container kind="{if ($role) then $role else ?kind}"
            type="{if ($role) then ($v($role || '_type'),$m:settings?container_defaults($role))[1] else ?type}">
          <xsl:for-each select="$m:container-attributes">
            <xsl:variable name="value" select="if ($role and . = ('barcode','location')) then $v($role || '_' || .) else $item(.)"/>
            <xsl:if test="$value"><xsl:attribute name="{.}" select="$value"/></xsl:if>
          </xsl:for-each>
          <xsl:value-of select="$indicator"/>
        </car:container>
      </xsl:if>
    </xsl:for-each>
  </xsl:function>

  <!-- Group the sheet at each depth. Each row belongs to just one sibling group;
       leading zero-depth rows in that group are additional dates for its first row. -->
  <xsl:function name="m:components" as="element(car:component)*">
    <xsl:param name="rows" as="map(*)*"/><xsl:param name="depth" as="xs:integer"/>
    <xsl:for-each-group select="$rows" group-starting-with=".[?v?depth = string($depth)]">
      <xsl:variable name="r" select="."/><xsl:variable name="v" select="?v"/>
      <xsl:variable name="tail" select="tail(current-group())"/>
      <xsl:variable name="first-child" select="(index-of($tail?v?depth,string($depth + 1))[1], count($tail)+1)[1]"/>
      <car:component level="{$m:levels($v?level)?ead_level}" source-row="{?n}">
        <xsl:if test="$m:levels($v?level)?ead_level='otherlevel'"><xsl:attribute name="otherlevel" select="$v?level"/></xsl:if>
        <xsl:if test="$v?level='series' and $v?series_no"><car:identifier kind="unitid"><xsl:value-of select="$v?series_no"/></car:identifier></xsl:if>
        <xsl:if test="$v?title"><xsl:sequence select="m:title($v?title)"/></xsl:if>
        <xsl:sequence select="m:points(?details?creators?*[?scope='component'],true())"/>
        <xsl:sequence select="($r, subsequence($tail,1,$first-child - 1)) ! m:date(?v,?n)"/>
        <xsl:if test="$v?extent_no"><xsl:sequence select="m:extent($v?extent_no,$v?extent_unit)"/></xsl:if>
        <xsl:if test="$v?physdesc"><car:extent kind="unstructured"><car:display><xsl:value-of select="$v?physdesc"/></car:display></car:extent></xsl:if>
        <xsl:sequence select="m:containers($r)"/>
        <xsl:if test="$v?language"><car:language code="{$v?language}"><xsl:value-of select="$v?language"/></car:language></xsl:if>
        <xsl:sequence select="m:notes($v,'component'), m:access(?details?access_points?*[?scope='component']),
          m:components(subsequence($tail,$first-child), $depth + 1)"/>
      </car:component>
    </xsl:for-each-group>
  </xsl:function>

  <xsl:function name="m:collection-data" as="map(*)">
    <xsl:param name="rows" as="map(*)*"/>
    <xsl:sequence select="map:merge(for $code in $m:collection-fields/@code/string() return
      let $values := $rows?v ! .($code) return if (exists($values)) then map:entry($code,$values[1]) else ())"/>
  </xsl:function>
  <xsl:function name="m:collection-description" as="map(*)">
    <xsl:param name="v" as="map(*)"/>
    <xsl:sequence select="map:merge(for $key in map:keys($v)[starts-with(.,'col_')] return map:entry(substring($key,5),$v($key)))"/>
  </xsl:function>
  <xsl:function name="m:csv-record" as="element(car:record)">
    <xsl:param name="rows" as="map(*)*"/><xsl:param name="v" as="map(*)"/>
    <xsl:param name="description-defaults" as="map(*)"/>
    <xsl:variable name="description" select="m:collection-description($v)"/>
    <xsl:variable name="token" select="format-dateTime(adjust-dateTime-to-timezone(current-dateTime(),xs:dayTimeDuration('PT0H')), '[Y0001][M01][D01][H01][m01][s01][f000001]')"/>
    <car:record schema-version="1"><car:resource source-row="3">
      <car:identifier kind="local" primary="true"><xsl:value-of select="($v?call_number,$m:defaults?call_number || '-' || $token)[1]"/></car:identifier>
      <xsl:if test="empty($v?collection_name) or empty($v?call_number)"><car:identifier kind="staging">incomplete collection information</car:identifier></xsl:if>
      <xsl:sequence select="m:title(($v?collection_name,$m:defaults?collection_name)[1])"/>
      <xsl:if test="$v?repository or $v?repo_code"><car:repository code="{$v?repo_code}" country="{$v?repo_country}"><xsl:value-of select="$v?repository"/></car:repository></xsl:if>
      <xsl:sequence select="m:points($rows?details?creators?*[?scope='collection'],true())"/>
      <xsl:sequence select="m:date(if ($description?date_expr or $description?year_begin) then $description else map{'date_expr':$description-defaults?date_expression},3)"/>
      <xsl:if test="exists(($v?col_extent_no,$description-defaults?extent_number))">
        <xsl:sequence select="m:extent(($v?col_extent_no,$description-defaults?extent_number)[1], ($v?col_extent_unit,$description-defaults?extent_unit)[1])"/>
      </xsl:if>
      <xsl:if test="$v?col_container_summary"><car:extent kind="carrier"><car:display><xsl:value-of select="$v?col_container_summary"/></car:display></car:extent></xsl:if>
      <xsl:for-each select="($v?col_language,$description-defaults?language)[1]">
        <car:language code="{.}"><xsl:value-of select="."/></car:language>
      </xsl:for-each>
      <car:finding-aid ead-id="{$v?ead_id}" url="{$v?fa_url}" bib-id="{$v?bib_id}">
        <xsl:for-each select="($v?fa_language,$description-defaults?finding_aid_language)[1]"><xsl:attribute name="language" select="."/></xsl:for-each>
        <xsl:for-each select="($v?fa_script,$description-defaults?finding_aid_script)[1]"><xsl:attribute name="script" select="."/></xsl:for-each>
      </car:finding-aid>
      <xsl:sequence select="m:notes($v,'collection'), m:access($rows?details?access_points?*[?scope='collection']),
        m:components($rows[exists(?v?depth)],1)"/>
    </car:resource></car:record>
  </xsl:function>
</xsl:stylesheet>
