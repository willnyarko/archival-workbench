<?xml version="1.0" encoding="UTF-8"?>
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors" xmlns:svrl="http://purl.oclc.org/dsdl/svrl" xmlns:m="urn:yale:bulk-import-workflow:local" exclude-result-prefixes="xs err svrl m">
  <xsl:import-schema namespace="urn:isbn:1-931666-22-9" schema-location="../../schemas/standard/ead2002/ead.xsd" use-when="system-property('xsl:is-schema-aware') = 'yes'"/>
  <!-- Saxon-EE performs the schema check in the oXygen scenarios. A runner outside oXygen validates against the XSD itself and says so through this parameter. -->
  <xsl:param name="external-schema-validation" as="xs:boolean" select="false()"/>
  <xsl:template name="m:check-ead-output">
    <xsl:param name="ead" as="element()"/>
    <output-check>
      <xsl:if test="true()" use-when="system-property('xsl:is-schema-aware') = 'yes'">
        <xsl:try>
          <xsl:variable name="validated" as="element()"><xsl:copy-of select="$ead" validation="strict"/></xsl:variable>
          <check concept="output-schema" layer="format" status="passed" nodes="{count($validated/descendant-or-self::*)}"/>
          <xsl:catch><check concept="output-schema" layer="format" status="blocked"/><xsl:sequence select="m:issue('format-invalid', (), '', (), map{})"/><diagnostic code="{$err:code}"><xsl:value-of select="$err:description"/></diagnostic></xsl:catch>
        </xsl:try>
      </xsl:if>
      <xsl:if test="true()" use-when="system-property('xsl:is-schema-aware') != 'yes'">
        <check concept="output-schema" layer="format" status="{if ($external-schema-validation) then 'not-run' else 'blocked'}"/>
        <xsl:if test="not($external-schema-validation)"><xsl:sequence select="m:issue('schema-engine', (), '', (), map{})"/></xsl:if>
      </xsl:if>
      <xsl:try>
        <xsl:variable name="document" as="document-node()"><xsl:document><xsl:sequence select="$ead"/></xsl:document></xsl:variable>
        <xsl:variable name="result" select="transform(map{'stylesheet-location':resolve-uri('../../schemas/local/schematron/ead2002-validator.xsl', static-base-uri()), 'source-node':$document})?output"/>
        <xsl:variable name="failed" select="$result//svrl:failed-assert"/>
        <check concept="output-rules" layer="format" status="{if ($failed) then 'blocked' else 'passed'}"/>
        <xsl:if test="$failed"><xsl:sequence select="m:issue('format-invalid', (), '', (), map{})"/><diagnostic><xsl:sequence select="$failed"/></diagnostic></xsl:if>
        <xsl:catch><check concept="output-rules" layer="format" status="blocked"/><xsl:sequence select="m:issue('format-invalid', (), '', (), map{})"/><diagnostic code="{$err:code}"><xsl:value-of select="$err:description"/></diagnostic></xsl:catch>
      </xsl:try>
    </output-check>
  </xsl:template>
</xsl:stylesheet>
