<?xml version="1.0" encoding="UTF-8"?>
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:map="http://www.w3.org/2005/xpath-functions/map"
  xmlns:csv="urn:yale:csv:1" xmlns:m="urn:yale:bulk-import-workflow:local" exclude-result-prefixes="#all">

  <xsl:include href="source-metadata.xsl"/>
  <xsl:variable name="m:fields" select="doc('../../vocabularies/csv-fields.xml')/fields/field"/>
  <xsl:variable name="m:catalog" select="map:merge($m:fields ! map:entry(string(@code), .))"/>
  <xsl:variable name="m:yale-csv-full-headers" select="$m:fields/@code/string()"/>
  <xsl:function name="m:vocab" as="map(*)">
    <xsl:param name="name" as="xs:string"/>
    <xsl:sequence select="json-doc(resolve-uri('../../vocabularies/' || $name || '.json', static-base-uri()))"/>
  </xsl:function>
  <xsl:variable name="m:settings" select="m:vocab('settings')"/>
  <xsl:variable name="m:levels" select="m:vocab('levels')?levels"/>
  <xsl:variable name="m:container-types" select="m:vocab('container-types')?types"/>
  <xsl:variable name="m:vocabularies" select="map{'level':$m:levels, 'container-type':$m:container-types,
    'date-type':m:vocab('date-types')?types,
    'extent-unit':m:vocab('extent-units')?units, 'language':m:vocab('languages')?languages, 'script':m:vocab('scripts')?scripts}"/>

  <xsl:function name="m:trim" as="xs:string">
    <xsl:param name="value" as="xs:string?"/>
    <xsl:sequence select="replace(string($value), '^[\s\p{Zs}]+|[\s\p{Zs}]+$', '')"/>
  </xsl:function>
  <xsl:function name="m:token-key" as="xs:string">
    <xsl:param name="value" as="xs:string"/>
    <xsl:sequence select="lower-case(replace($value, '[\s\p{Zs}_-]+', ''))"/>
  </xsl:function>
  <!-- Index each code and each display label once. If two codes share a label, the text is kept exactly as it was entered. -->
  <xsl:variable name="m:aliases" select="map:merge(for $kind in map:keys($m:vocabularies) return
    let $list := $m:vocabularies($kind) return map:entry($kind, map:merge(
      for $code in map:keys($list) return distinct-values(($code, $list($code)?display) ! m:token-key(.)) ! map:entry(., $code),
      map{'duplicates':'combine'})))"/>

  <xsl:function name="m:normalize-container" as="xs:string">
    <xsl:param name="value" as="xs:string"/>
    <xsl:variable name="n" select="replace($value, '^(box|folder)[\s\p{Zs}]+', '', 'i')"/>
    <xsl:sequence select="if (matches($n, '^[0-9]+([\s\p{Zs}]*-[\s\p{Zs}]*[0-9]+)?$'))
      then string-join(tokenize($n, '[\s\p{Zs}]*-[\s\p{Zs}]*') ! string(xs:integer(.)), '-') else $n"/>
  </xsl:function>
  <xsl:function name="m:usual-container" as="xs:boolean">
    <xsl:param name="value" as="xs:string"/>
    <xsl:sequence select="if (matches($value, '^[0-9]+-[0-9]+$')) then xs:integer(substring-after($value,'-')) gt
      xs:integer(substring-before($value,'-')) else matches($value, '^[0-9]+$')"/>
  </xsl:function>
  <xsl:function name="m:normalize" as="xs:string">
    <xsl:param name="code" as="xs:string"/>
    <xsl:param name="raw" as="xs:string"/>
    <xsl:variable name="v" select="m:trim($raw)"/>
    <xsl:variable name="kind" select="string($m:catalog($code)/@kind)"/>
    <xsl:variable name="aliases" select="if (map:contains($m:aliases,$kind)) then $m:aliases($kind)(m:token-key($v)) else ()"/>
    <xsl:sequence select="if (count($aliases) = 1) then $aliases else if ($kind = 'container') then m:normalize-container($v)
      else if ($code = ('depth','series_no') and matches($v, '^[0-9]+$')) then string(xs:integer($v)) else $v"/>
  </xsl:function>

  <!-- Only populated, recognized cells enter the record. Keep original text for the audit. -->
  <xsl:function name="m:rows" as="map(*)*">
    <xsl:param name="table" as="element(csv:table)"/>
    <xsl:variable name="codes" select="m:csv-headers($table)"/>
    <xsl:variable name="indices" select="for $i in 1 to count($codes) return $i[map:contains($m:catalog,$codes[$i])]"/>
    <xsl:for-each select="$table/csv:record[position() gt 2]">
      <xsl:variable name="cells" select="csv:field"/>
      <xsl:variable name="raw" select="map:merge(for $i in $indices return
        let $v := string($cells[$i]) return if (m:trim($v) != '') then map:entry($codes[$i], $v) else ())"/>
      <xsl:if test="map:size($raw)">
        <xsl:sequence select="map{'n':xs:integer(@number), 'raw':$raw,
          'v':map:merge(map:keys($raw) ! map:entry(.,m:normalize(.,$raw(.)))),
          'details':map:merge(map:keys($raw)[$m:catalog(.)/@kind='source-list'] ! map:entry(.,m:decode-list(.,$raw(.))))}"/>
      </xsl:if>
    </xsl:for-each>
  </xsl:function>
  <xsl:function name="m:field-label" as="xs:string">
    <xsl:param name="code" as="xs:string"/>
    <xsl:param name="table" as="element(csv:table)?"/>
    <xsl:variable name="i" select="index-of(m:csv-headers($table), $code)[1]"/>
    <xsl:sequence select="string(($table/csv:record[2]/csv:field[$i][normalize-space()],
      $m:catalog($code)/@label, $code)[1])"/>
  </xsl:function>

  <xsl:function name="m:date-display" as="xs:string">
    <xsl:param name="normal" as="xs:string"/>
    <xsl:sequence select="string-join(for $endpoint in tokenize($normal,'/') return
      let $p := tokenize($endpoint,'-') return string-join(($p[1], $p[2] ! $m:settings?months(xs:integer(.)),
      $p[3] ! string(xs:integer(.))), ' '), '–')"/>
  </xsl:function>
  <xsl:function name="m:yale-title-markup-valid" as="xs:boolean">
    <xsl:param name="value" as="xs:string"/>
    <xsl:sequence select="not(matches(replace($value, '&lt;title&gt;[^&lt;&gt;]+&lt;/title&gt;', '', 'i'), '&lt;/?title', 'i'))
      and not(matches($value, '&lt;title&gt;\s*&lt;/title&gt;', 'i'))"/>
  </xsl:function>
</xsl:stylesheet>
