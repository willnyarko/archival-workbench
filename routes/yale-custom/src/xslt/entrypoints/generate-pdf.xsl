<?xml version='1.0' encoding='UTF-8'?>
<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:car="urn:yale:canonical-archival-record:1" xmlns:pjob="urn:yale:archival-pdf-job:1" xmlns:m="urn:yale:bulk-import-workflow:local" version="3.0" exclude-result-prefixes="xs car pjob m">
  <xsl:include href="../reader/yale-csv-to-canonical.xsl"/>
  <xsl:include href="../reader/ead-to-canonical.xsl"/>
  <xsl:include href="../lib/validation-core.xsl"/>
  <xsl:include href="../lib/yale-csv-validation.xsl"/>
  <xsl:include href="../lib/evaluate-input.xsl"/>
  <xsl:include href="../projections/validation-report.xsl"/>
  <xsl:include href="../projections/canonical-to-pdf.xsl"/>
  <xsl:param name="input-uri" as="xs:string" select="''"/>
  <xsl:param name="source-kind" as="xs:string" select="''"/>
  <xsl:param name="source-status" as="xs:string" select="'prepublication'"/>
  <xsl:param name="collection-id" as="xs:string" select="''"/>
  <xsl:param name="collection-title" as="xs:string" select="''"/>
  <xsl:template match="/transform-input | /pjob:pdf-job | /yale-custom-csv | /car:record | /*[local-name() = 'ead']">
    <xsl:variable name="source" select="if (self::pjob:pdf-job) then resolve-uri(string(@href), base-uri(.)) else if (self::yale-custom-csv) then m:csv-uri(.) else if (self::car:record or local-name() = 'ead') then string(base-uri(.)) else $input-uri"/>
    <xsl:variable name="kind" select="if (self::car:record) then 'canonical' else if (self::pjob:pdf-job and @source-kind) then string(@source-kind) else $source-kind"/>
    <xsl:variable name="evaluation" as="element(evaluation)">
      <xsl:call-template name="m:evaluate-input">
        <xsl:with-param name="source" select="$source"/>
        <xsl:with-param name="source-kind" select="$kind"/>
      </xsl:call-template>
    </xsl:variable>
    <xsl:if test="$source != ''">
      <xsl:call-template name="m:save-report">
        <xsl:with-param name="report" select="$evaluation/validation-report"/>
      </xsl:call-template>
    </xsl:if>
    <xsl:choose>
      <xsl:when test="$evaluation/validation-report/@errors = '0'">
        <xsl:call-template name="m:render-pdf">
          <xsl:with-param name="record" select="$evaluation/car:record"/>
          <xsl:with-param name="status" select="string((@source-status, $source-status)[1])"/>
        </xsl:call-template>
      </xsl:when>
      <xsl:otherwise>
        <xsl:call-template name="m:blocked-pdf">
          <xsl:with-param name="report" select="$evaluation/validation-report"/>
        </xsl:call-template>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:template>
</xsl:stylesheet>
