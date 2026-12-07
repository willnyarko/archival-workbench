<?xml version='1.0' encoding='UTF-8'?>
<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:car="urn:yale:canonical-archival-record:1" xmlns:m="urn:yale:bulk-import-workflow:local" version="3.0" exclude-result-prefixes="xs car m">
  <xsl:include href="../reader/yale-csv-to-canonical.xsl"/>
  <xsl:include href="../reader/ead-to-canonical.xsl"/>
  <xsl:include href="../lib/validation-core.xsl"/>
  <xsl:include href="../lib/yale-csv-validation.xsl"/>
  <xsl:include href="../lib/evaluate-input.xsl"/>
  <xsl:include href="../projections/validation-report.xsl"/>
  <xsl:include href="../projections/canonical-to-tree.xsl"/>
  <xsl:output method="html" html-version="5" encoding="UTF-8"/>
  <xsl:param name="input-uri" as="xs:string" select="''"/>
  <xsl:template match="/transform-input | /*[local-name() = 'ead'] | /yale-custom-csv">
    <xsl:variable name="source" select="if (self::yale-custom-csv) then m:csv-uri(.) else if (local-name() = 'ead') then string(base-uri(.)) else $input-uri"/>
    <xsl:variable name="evaluation" as="element(evaluation)">
      <xsl:call-template name="m:evaluate-input">
        <xsl:with-param name="source" select="$source"/>
      </xsl:call-template>
    </xsl:variable>
    <xsl:if test="$source != ''">
      <xsl:call-template name="m:save-report">
        <xsl:with-param name="report" select="$evaluation/validation-report"/>
      </xsl:call-template>
    </xsl:if>
    <xsl:call-template name="m:render-tree">
      <xsl:with-param name="record" select="$evaluation/car:record"/>
      <xsl:with-param name="report" select="$evaluation/validation-report"/>
    </xsl:call-template>
  </xsl:template>
</xsl:stylesheet>
