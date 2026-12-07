<?xml version="1.0" encoding="UTF-8"?>
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:csv="urn:yale:csv:1"
  xmlns:m="urn:yale:bulk-import-workflow:local" exclude-result-prefixes="#all">

  <xsl:function name="m:csv-uri" as="xs:string">
    <xsl:param name="driver" as="element()"/>
    <xsl:sequence select="resolve-uri($driver/@href, base-uri($driver))"/>
  </xsl:function>

  <!-- A token is one complete field and its separator. A quoted field can span lines.
       Unmatched input is a syntax error; it is never silently skipped. -->
  <xsl:function name="m:parse-csv-uri" as="element(csv:table)">
    <xsl:param name="uri" as="xs:string"/>
    <xsl:variable name="text" select="replace(replace(unparsed-text($uri, 'UTF-8'), '^&#xFEFF;', ''), '&#13;&#10;?', '&#10;')"/>
    <xsl:variable name="tokens" as="element()*">
      <xsl:analyze-string select="if (ends-with($text, '&#10;')) then $text else concat($text, '&#10;')"
          regex="(&quot;[^&quot;]*(&quot;&quot;[^&quot;]*)*&quot;[ &#9;]*|[^&quot;,&#10;]*)(,|&#10;)">
        <xsl:matching-substring>
          <csv:field>
            <xsl:if test="regex-group(3) = '&#10;'"><xsl:attribute name="end">true</xsl:attribute></xsl:if>
            <xsl:variable name="field" select="regex-group(1)"/>
            <xsl:value-of select="if (starts-with($field, '&quot;'))
              then replace(replace($field, '^&quot;|&quot;[ &#9;]*$', ''), '&quot;&quot;', '&quot;') else $field"/>
          </csv:field>
        </xsl:matching-substring>
        <xsl:non-matching-substring><csv:bad/></xsl:non-matching-substring>
      </xsl:analyze-string>
    </xsl:variable>
    <csv:table source="{$uri}" malformed="{exists($tokens/self::csv:bad)}">
      <xsl:for-each-group select="$tokens[self::csv:field]" group-ending-with="csv:field[@end]">
        <csv:record number="{position()}"><xsl:sequence select="current-group()"/></csv:record>
      </xsl:for-each-group>
    </csv:table>
  </xsl:function>

  <xsl:function name="m:csv-headers" as="xs:string*">
    <xsl:param name="table" as="element(csv:table)?"/>
    <xsl:sequence select="$table/csv:record[1]/csv:field/string()"/>
  </xsl:function>

  <xsl:function name="m:csv-escape" as="xs:string">
    <xsl:param name="value" as="xs:string"/>
    <xsl:sequence select="concat('&quot;', replace($value, '&quot;', '&quot;&quot;'), '&quot;')"/>
  </xsl:function>
</xsl:stylesheet>
