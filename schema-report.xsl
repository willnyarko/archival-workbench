<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:m="urn:yale:bulk-import-workflow:local" exclude-result-prefixes="m">
  <xsl:import href="../routes/yale-custom/src/xslt/entrypoints/generate-aspace-ead.xsl"/>
  <xsl:output method="html" encoding="UTF-8" html-version="5"/>
  <xsl:param name="ead-link" select="''"/>
  <xsl:template match="/">
    <xsl:call-template name="m:render-report">
      <xsl:with-param name="report" select="validation-report"/>
      <xsl:with-param name="ead-uri" select="$ead-link"/>
    </xsl:call-template>
  </xsl:template>
</xsl:stylesheet>
