<?xml version='1.0' encoding='UTF-8'?>
<!-- Identify supported EAD encodings from the XML root; callers supply their
     CSV kind separately. Unknown XML stops instead of being parsed as CSV. -->
<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:m="urn:yale:bulk-import-workflow:local" version="3.0" exclude-result-prefixes="xs m">
  <!-- Adding an encoding also requires reviewing its reader mappings. -->
  <xsl:variable name="m:xml-source-kinds" as="element(m:kind)+">
    <m:kind namespace="http://ead3.archivists.org/schema/" name="ead3" family="ead"/>
    <m:kind namespace="urn:isbn:1-931666-22-9" name="ead2002" family="ead"/>
  </xsl:variable>
  <!-- A known namespace alone does not make an arbitrary XML root an EAD. -->
  <xsl:function name="m:kind-of-root" as="xs:string">
    <xsl:param name="root" as="element()"/>
    <xsl:sequence select="if (local-name($root) = 'ead')       then string(($m:xml-source-kinds[@namespace = namespace-uri($root)]/@name, '')[1])       else ''"/>
  </xsl:function>
  <xsl:function name="m:is-ead-kind" as="xs:boolean">
    <xsl:param name="kind" as="xs:string"/>
    <xsl:sequence select="$kind = $m:xml-source-kinds[@family = 'ead']/@name/string()"/>
  </xsl:function>
  <!-- Inspect markup before parsing: an EAD must never resolve an external DTD or entity. -->
  <xsl:function name="m:read-xml" as="document-node()">
    <xsl:param name="uri" as="xs:string"/>
    <xsl:variable name="text" select="unparsed-text($uri)"/>
    <xsl:if test="contains($text,'&lt;!DOCTYPE') and contains(replace($text,
      '&lt;!--.*?--&gt;|&lt;\?.*?\?&gt;|&lt;!\[CDATA\[.*?\]\]&gt;', '', 's'), '&lt;!DOCTYPE')">
      <xsl:sequence select="error(QName('urn:yale:bulk-import-workflow:local','unsafe-doctype'))"/>
    </xsl:if>
    <xsl:sequence select="parse-xml($text)"/>
  </xsl:function>
</xsl:stylesheet>
