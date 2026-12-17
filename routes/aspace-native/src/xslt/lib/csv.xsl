<?xml version="1.0" encoding="UTF-8"?>
<!-- Parse UTF-8 CSV into csv:table/record/field. Quoted fields support
     doubled quotes and embedded newlines. -->
<xsl:stylesheet version="3.0"
  xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:csv="urn:yale:csv:1"
  xmlns:m="urn:yale:bulk-import-workflow:local"
  exclude-result-prefixes="xs csv m">

  <xsl:function name="m:csv-uri" as="xs:string">
    <xsl:param name="driver" as="element()"/>
    <xsl:sequence select="resolve-uri(string($driver/@href), base-uri($driver))"/>
  </xsl:function>

  <xsl:function name="m:csv-record" as="element(csv:record)">
    <xsl:param name="number" as="xs:integer"/>
    <xsl:param name="values" as="xs:string*"/>
    <csv:record number="{$number}">
      <xsl:for-each select="$values">
        <csv:field index="{position()}">
          <xsl:value-of select="."/>
        </csv:field>
      </xsl:for-each>
    </csv:record>
  </xsl:function>

  <xsl:function name="m:parse-csv-uri" as="element(csv:table)">
    <xsl:param name="uri" as="xs:string"/>
    <xsl:variable name="text" select="unparsed-text($uri, 'UTF-8')" as="xs:string"/>
    <xsl:sequence select="m:parse-csv-text($text, $uri)"/>
  </xsl:function>

  <xsl:function name="m:parse-csv-text" as="element(csv:table)">
    <xsl:param name="text" as="xs:string"/>
    <xsl:param name="source" as="xs:string"/>
    <xsl:variable name="bom" select="codepoints-to-string(65279)" as="xs:string"/>
    <xsl:variable name="without-bom" select="if (starts-with($text, $bom)) then substring($text, 2) else $text" as="xs:string"/>
    <xsl:variable name="normalized" select="replace($without-bom, '&#13;&#10;?', '&#10;')" as="xs:string"/>
    <xsl:variable name="state" as="element(csv:state)">
      <xsl:iterate select="1 to string-length($normalized)">
        <xsl:param name="records" as="element(csv:record)*" select="()"/>
        <xsl:param name="row-number" as="xs:integer" select="1"/>
        <xsl:param name="fields" as="xs:string*" select="()"/>
        <xsl:param name="field" as="xs:string" select="''"/>
        <xsl:param name="in-quote" as="xs:boolean" select="false()"/>
        <xsl:param name="after-quote" as="xs:boolean" select="false()"/>
        <xsl:param name="at-field-start" as="xs:boolean" select="true()"/>
        <xsl:param name="skip" as="xs:boolean" select="false()"/>
        <xsl:param name="malformed" as="xs:boolean" select="false()"/>
        <xsl:param name="just-ended-row" as="xs:boolean" select="false()"/>
        <xsl:on-completion>
          <csv:state quote-balanced="{not($in-quote)}" malformed="{$malformed}">
            <xsl:sequence select="$records"/>
            <xsl:if test="not($just-ended-row) or exists($fields) or $field != ''">
              <xsl:sequence select="m:csv-record($row-number, ($fields, $field))"/>
            </xsl:if>
          </csv:state>
        </xsl:on-completion>
        <xsl:variable name="ch" select="substring($normalized, ., 1)" as="xs:string"/>
        <xsl:variable name="next" select="substring($normalized, . + 1, 1)" as="xs:string"/>
        <xsl:choose>
          <xsl:when test="$skip">
            <xsl:next-iteration>
              <xsl:with-param name="records" select="$records"/>
              <xsl:with-param name="row-number" select="$row-number"/>
              <xsl:with-param name="fields" select="$fields"/>
              <xsl:with-param name="field" select="$field"/>
              <xsl:with-param name="in-quote" select="$in-quote"/>
              <xsl:with-param name="after-quote" select="$after-quote"/>
              <xsl:with-param name="at-field-start" select="$at-field-start"/>
              <xsl:with-param name="skip" select="false()"/>
              <xsl:with-param name="malformed" select="$malformed"/>
              <xsl:with-param name="just-ended-row" select="$just-ended-row"/>
            </xsl:next-iteration>
          </xsl:when>
          <xsl:when test="$in-quote and $ch = '&quot;' and $next = '&quot;'">
            <xsl:next-iteration>
              <xsl:with-param name="records" select="$records"/>
              <xsl:with-param name="row-number" select="$row-number"/>
              <xsl:with-param name="fields" select="$fields"/>
              <xsl:with-param name="field" select="concat($field, '&quot;')"/>
              <xsl:with-param name="in-quote" select="true()"/>
              <xsl:with-param name="after-quote" select="false()"/>
              <xsl:with-param name="at-field-start" select="false()"/>
              <xsl:with-param name="skip" select="true()"/>
              <xsl:with-param name="malformed" select="$malformed"/>
              <xsl:with-param name="just-ended-row" select="false()"/>
            </xsl:next-iteration>
          </xsl:when>
          <xsl:when test="$in-quote and $ch = '&quot;'">
            <xsl:next-iteration>
              <xsl:with-param name="records" select="$records"/>
              <xsl:with-param name="row-number" select="$row-number"/>
              <xsl:with-param name="fields" select="$fields"/>
              <xsl:with-param name="field" select="$field"/>
              <xsl:with-param name="in-quote" select="false()"/>
              <xsl:with-param name="after-quote" select="true()"/>
              <xsl:with-param name="at-field-start" select="false()"/>
              <xsl:with-param name="skip" select="false()"/>
              <xsl:with-param name="malformed" select="$malformed"/>
              <xsl:with-param name="just-ended-row" select="false()"/>
            </xsl:next-iteration>
          </xsl:when>
          <xsl:when test="$in-quote">
            <xsl:next-iteration>
              <xsl:with-param name="records" select="$records"/>
              <xsl:with-param name="row-number" select="$row-number"/>
              <xsl:with-param name="fields" select="$fields"/>
              <xsl:with-param name="field" select="concat($field, $ch)"/>
              <xsl:with-param name="in-quote" select="true()"/>
              <xsl:with-param name="after-quote" select="false()"/>
              <xsl:with-param name="at-field-start" select="false()"/>
              <xsl:with-param name="skip" select="false()"/>
              <xsl:with-param name="malformed" select="$malformed"/>
              <xsl:with-param name="just-ended-row" select="false()"/>
            </xsl:next-iteration>
          </xsl:when>
          <xsl:when test="$after-quote and not($ch = (',', '&#10;')) and normalize-space($ch) != ''">
            <xsl:next-iteration>
              <xsl:with-param name="records" select="$records"/>
              <xsl:with-param name="row-number" select="$row-number"/>
              <xsl:with-param name="fields" select="$fields"/>
              <xsl:with-param name="field" select="concat($field, $ch)"/>
              <xsl:with-param name="in-quote" select="false()"/>
              <xsl:with-param name="after-quote" select="false()"/>
              <xsl:with-param name="at-field-start" select="false()"/>
              <xsl:with-param name="skip" select="false()"/>
              <xsl:with-param name="malformed" select="true()"/>
              <xsl:with-param name="just-ended-row" select="false()"/>
            </xsl:next-iteration>
          </xsl:when>
          <xsl:when test="$after-quote and normalize-space($ch) = '' and not($ch = '&#10;')">
            <xsl:next-iteration>
              <xsl:with-param name="records" select="$records"/>
              <xsl:with-param name="row-number" select="$row-number"/>
              <xsl:with-param name="fields" select="$fields"/>
              <xsl:with-param name="field" select="$field"/>
              <xsl:with-param name="in-quote" select="false()"/>
              <xsl:with-param name="after-quote" select="true()"/>
              <xsl:with-param name="at-field-start" select="false()"/>
              <xsl:with-param name="skip" select="false()"/>
              <xsl:with-param name="malformed" select="$malformed"/>
              <xsl:with-param name="just-ended-row" select="false()"/>
            </xsl:next-iteration>
          </xsl:when>
          <xsl:when test="$ch = '&quot;' and $at-field-start">
            <xsl:next-iteration>
              <xsl:with-param name="records" select="$records"/>
              <xsl:with-param name="row-number" select="$row-number"/>
              <xsl:with-param name="fields" select="$fields"/>
              <xsl:with-param name="field" select="$field"/>
              <xsl:with-param name="in-quote" select="true()"/>
              <xsl:with-param name="after-quote" select="false()"/>
              <xsl:with-param name="at-field-start" select="false()"/>
              <xsl:with-param name="skip" select="false()"/>
              <xsl:with-param name="malformed" select="$malformed"/>
              <xsl:with-param name="just-ended-row" select="false()"/>
            </xsl:next-iteration>
          </xsl:when>
          <xsl:when test="$ch = ','">
            <xsl:next-iteration>
              <xsl:with-param name="records" select="$records"/>
              <xsl:with-param name="row-number" select="$row-number"/>
              <xsl:with-param name="fields" select="($fields, $field)"/>
              <xsl:with-param name="field" select="''"/>
              <xsl:with-param name="in-quote" select="false()"/>
              <xsl:with-param name="after-quote" select="false()"/>
              <xsl:with-param name="at-field-start" select="true()"/>
              <xsl:with-param name="skip" select="false()"/>
              <xsl:with-param name="malformed" select="$malformed"/>
              <xsl:with-param name="just-ended-row" select="false()"/>
            </xsl:next-iteration>
          </xsl:when>
          <xsl:when test="$ch = '&#10;'">
            <xsl:next-iteration>
              <xsl:with-param name="records" select="($records, m:csv-record($row-number, ($fields, $field)))"/>
              <xsl:with-param name="row-number" select="$row-number + 1"/>
              <xsl:with-param name="fields" select="()"/>
              <xsl:with-param name="field" select="''"/>
              <xsl:with-param name="in-quote" select="false()"/>
              <xsl:with-param name="after-quote" select="false()"/>
              <xsl:with-param name="at-field-start" select="true()"/>
              <xsl:with-param name="skip" select="false()"/>
              <xsl:with-param name="malformed" select="$malformed"/>
              <xsl:with-param name="just-ended-row" select="true()"/>
            </xsl:next-iteration>
          </xsl:when>
          <xsl:otherwise>
            <xsl:next-iteration>
              <xsl:with-param name="records" select="$records"/>
              <xsl:with-param name="row-number" select="$row-number"/>
              <xsl:with-param name="fields" select="$fields"/>
              <xsl:with-param name="field" select="concat($field, $ch)"/>
              <xsl:with-param name="in-quote" select="false()"/>
              <xsl:with-param name="after-quote" select="false()"/>
              <xsl:with-param name="at-field-start" select="false()"/>
              <xsl:with-param name="skip" select="false()"/>
              <xsl:with-param name="malformed" select="$malformed or $ch = '&quot;'"/>
              <xsl:with-param name="just-ended-row" select="false()"/>
            </xsl:next-iteration>
          </xsl:otherwise>
        </xsl:choose>
      </xsl:iterate>
    </xsl:variable>
    <csv:table source="{$source}" quote-balanced="{$state/@quote-balanced}" malformed="{$state/@malformed}">
      <xsl:sequence select="$state/csv:record"/>
    </csv:table>
  </xsl:function>

  <xsl:function name="m:csv-row-value" as="xs:string">
    <xsl:param name="row" as="element(csv:record)?"/>
    <xsl:param name="header" as="xs:string"/>
    <xsl:param name="headers" as="xs:string*"/>
    <xsl:variable name="position" select="index-of($headers, $header)[1]" as="xs:integer?"/>
    <xsl:sequence select="if (exists($row) and exists($position)) then string($row/csv:field[@index = $position]) else ''"/>
  </xsl:function>

  <xsl:function name="m:native-data-rows" as="element(csv:record)*">
    <xsl:param name="table" as="element(csv:table)"/>
    <xsl:sequence select="$table/csv:record[position() gt 1]
      [not(position() = 1 and lower-case(normalize-space(csv:field[1])) = 'field name')]
      [csv:field[normalize-space(.) != '']]"/>
  </xsl:function>

  <xsl:function name="m:csv-headers" as="xs:string*">
    <xsl:param name="table" as="element(csv:table)"/>
    <xsl:sequence select="$table/csv:record[1]/csv:field ! string(.)"/>
  </xsl:function>

  <!-- Wraps one CSV field for output: everything is quoted, and an embedded
       quotation mark is doubled, which is what the ArchivesSpace importer and
       Excel both expect. -->
  <xsl:function name="m:csv-escape" as="xs:string">
    <xsl:param name="value" as="item()*"/>
    <xsl:variable name="text" select="string-join($value ! string(.), ' ')" as="xs:string"/>
    <xsl:sequence select="concat('&quot;', replace($text, '&quot;', '&quot;&quot;'), '&quot;')"/>
  </xsl:function>
</xsl:stylesheet>
