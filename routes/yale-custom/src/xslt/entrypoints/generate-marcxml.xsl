<?xml version='1.0' encoding='UTF-8'?>
<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:car="urn:yale:canonical-archival-record:1" xmlns:m="urn:yale:bulk-import-workflow:local" version="3.0" exclude-result-prefixes="xs car m">
  <xsl:include href="../reader/yale-csv-to-canonical.xsl"/>
  <xsl:include href="../reader/ead-to-canonical.xsl"/>
  <xsl:include href="../lib/validation-core.xsl"/>
  <xsl:include href="../lib/yale-csv-validation.xsl"/>
  <xsl:include href="../lib/evaluate-input.xsl"/>
  <xsl:include href="../projections/validation-report.xsl"/>
  <xsl:include href="../projections/canonical-to-marc21.xsl"/>
  <xsl:output method="xml" indent="yes" encoding="UTF-8"/>
  <xsl:param name="input-uri" as="xs:string" select="''"/>
  <xsl:template match="/transform-input | /yale-custom-csv | /*[local-name() = 'ead']">
    <xsl:variable name="source" select="if (self::yale-custom-csv) then m:csv-uri(.) else if (local-name() = 'ead') then string(base-uri(.)) else $input-uri"/>
    <xsl:variable name="evaluation" as="element(evaluation)">
      <xsl:call-template name="m:evaluate-input">
        <xsl:with-param name="source" select="$source"/>
        <xsl:with-param name="operation" select="'marc'"/>
      </xsl:call-template>
    </xsl:variable>
    <xsl:variable name="resource" select="$evaluation/car:record/car:resource"/>
    <xsl:variable name="extra" select="if ($resource and ($resource/car:identifier[@kind = 'staging'] or normalize-space($resource/car:title) = '' or empty($resource/car:identifier[@kind = 'local'][normalize-space(.) != '']))) then m:issue('marc-incomplete', (), 'collection_name', (), map{}) else ()"/>
    <xsl:variable name="report" as="element(validation-report)">
      <xsl:call-template name="m:make-report">
        <xsl:with-param name="source" select="$source"/>
        <xsl:with-param name="format" select="string($evaluation/validation-report/@format)"/>
        <xsl:with-param name="diagnostics" select="$evaluation/validation-report/diagnostic"/>
        <xsl:with-param name="issues" select="$evaluation/validation-report/issue, $extra"/>
        <xsl:with-param name="entry-checked" select="$evaluation/validation-report/@entry-checked = 'true'"/>
        <xsl:with-param name="canonical-checked" select="exists($evaluation/car:record)"/>
        <xsl:with-param name="components" select="xs:integer($evaluation/validation-report/@components)"/>
      </xsl:call-template>
    </xsl:variable>
    <xsl:if test="$source != ''">
      <xsl:call-template name="m:save-report">
        <xsl:with-param name="report" select="$report"/>
      </xsl:call-template>
    </xsl:if>
    <xsl:choose>
      <xsl:when test="$report/@errors = '0'">
        <xsl:call-template name="m:canonical-to-marc21">
          <xsl:with-param name="record" select="$evaluation/car:record"/>
        </xsl:call-template>
      </xsl:when>
      <xsl:otherwise>
        <preparation-blocked>
          <message>
            <xsl:value-of select="m:ui('stopped')"/>
          </message>
        </preparation-blocked>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:template>
</xsl:stylesheet>
