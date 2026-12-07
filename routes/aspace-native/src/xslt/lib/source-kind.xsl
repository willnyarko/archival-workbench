<?xml version="1.0" encoding="UTF-8"?>
<!-- Identify supported EAD encodings from the XML root; callers supply their
     CSV kind separately. Unknown XML stops instead of being parsed as CSV. -->
<xsl:stylesheet version="3.0"
  xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:m="urn:yale:bulk-import-workflow:local"
  exclude-result-prefixes="xs m">

  <!-- Adding an encoding also requires reviewing its reader mappings. -->
  <xsl:variable name="m:xml-source-kinds" as="element(m:kind)+">
    <m:kind namespace="http://ead3.archivists.org/schema/" name="ead3"    family="ead"/>
    <m:kind namespace="urn:isbn:1-931666-22-9"             name="ead2002" family="ead"/>
  </xsl:variable>

  <!-- A known namespace alone does not make an arbitrary XML root an EAD. -->
  <xsl:function name="m:kind-of-root" as="xs:string">
    <xsl:param name="root" as="element()"/>
    <xsl:sequence select="if (local-name($root) = 'ead')
      then string(($m:xml-source-kinds[@namespace = namespace-uri($root)]/@name, '')[1])
      else ''"/>
  </xsl:function>

  <xsl:function name="m:is-ead-kind" as="xs:boolean">
    <xsl:param name="kind" as="xs:string"/>
    <xsl:sequence select="$kind = $m:xml-source-kinds[@family = 'ead']/@name/string()"/>
  </xsl:function>

  <xsl:function name="m:unknown-xml-message" as="xs:string">
    <xsl:param name="root" as="element()"/>
    <xsl:sequence select="concat(
      'This XML root is ', local-name($root), ' (namespace ',
      (if (namespace-uri($root) = '') then '(none)' else concat('&quot;', namespace-uri($root), '&quot;')),
      '). Open a CSV spreadsheet or a supported EAD export.')"/>
  </xsl:function>

  <!-- Return the registered EAD encoding. -->
  <xsl:function name="m:ead-kind-of" as="xs:string">
    <xsl:param name="root" as="element()"/>
    <xsl:variable name="known" select="m:kind-of-root($root)" as="xs:string"/>
    <xsl:if test="$known = ''">
      <xsl:message terminate="yes">
        <xsl:value-of select="m:unknown-xml-message($root)"/>
      </xsl:message>
    </xsl:if>
    <xsl:sequence select="$known"/>
  </xsl:function>

  <!-- Classify a scenario's input. CSV must be readable; XML must have a
       registered EAD root. -->
  <xsl:function name="m:detect-source-kind" as="xs:string">
    <xsl:param name="uri" as="xs:string"/>
    <xsl:param name="sheet-kind" as="xs:string"/>
    <xsl:choose>
      <xsl:when test="ends-with(lower-case($uri), '.csv')">
        <xsl:choose>
          <xsl:when test="unparsed-text-available($uri, 'UTF-8')">
            <xsl:sequence select="$sheet-kind"/>
          </xsl:when>
          <xsl:otherwise>
            <xsl:message terminate="yes">The CSV file cannot be read: <xsl:value-of select="$uri"/>.</xsl:message>
          </xsl:otherwise>
        </xsl:choose>
      </xsl:when>
      <xsl:when test="doc-available($uri)">
        <xsl:variable name="root" select="doc($uri)/*" as="element()"/>
        <xsl:variable name="known" select="m:kind-of-root($root)" as="xs:string"/>
        <xsl:if test="$known = ''">
          <xsl:message terminate="yes">
            <xsl:value-of select="m:unknown-xml-message($root)"/>
          </xsl:message>
        </xsl:if>
        <xsl:sequence select="$known"/>
      </xsl:when>
      <xsl:otherwise>
        <xsl:message terminate="yes">This input is neither a readable .csv spreadsheet nor a well-formed EAD2002/EAD3 XML document: <xsl:value-of select="$uri"/>.</xsl:message>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:function>
</xsl:stylesheet>
