<?xml version='1.0' encoding='UTF-8'?>
<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:car="urn:yale:canonical-archival-record:1" xmlns:m="urn:yale:bulk-import-workflow:local" version="3.0" exclude-result-prefixes="xs car m">
  <xsl:include href="../reader/yale-csv-to-canonical.xsl"/>
  <xsl:include href="../reader/ead-to-canonical.xsl"/>
  <xsl:include href="../lib/validation-core.xsl"/>
  <xsl:include href="../lib/yale-csv-validation.xsl"/>
  <xsl:include href="../lib/evaluate-input.xsl"/>
  <xsl:include href="../projections/validation-report.xsl"/>
  <xsl:include href="../projections/canonical-to-ead2002.xsl"/>
  <xsl:include href="../lib/ead2002-output-validation.xsl"/>
  <xsl:output method="xml" indent="no" encoding="UTF-8"/>
  <xsl:param name="input-uri" as="xs:string" select="''"/>
  <xsl:template match="/transform-input | /yale-custom-csv">
    <xsl:variable name="source" select="if (self::yale-custom-csv) then m:csv-uri(.) else $input-uri"/>
    <xsl:variable name="evaluation" as="element(evaluation)">
      <xsl:call-template name="m:evaluate-input">
        <xsl:with-param name="source" select="$source"/><xsl:with-param name="operation" select="'prepare'"/>
        <xsl:with-param name="source-kind" select="'yale-custom-csv'"/>
      </xsl:call-template>
    </xsl:variable>
    <xsl:variable name="record" select="$evaluation/car:record"/>
    <xsl:variable name="ead" as="element()?">
      <xsl:if test="$evaluation/validation-report/@errors = '0'">
        <xsl:call-template name="m:canonical-to-ead2002">
          <xsl:with-param name="record" select="$record"/>
          <xsl:with-param name="missing" select="$evaluation/validation-report/issue[@id='placeholder']/@field/string()"/>
        </xsl:call-template>
      </xsl:if>
    </xsl:variable>
    <xsl:variable name="formal" as="element(output-check)?"><xsl:if test="$ead"><xsl:call-template name="m:check-ead-output"><xsl:with-param name="ead" select="$ead"/></xsl:call-template></xsl:if></xsl:variable>
    <xsl:variable name="projection-issues" as="element(issue)*">
      <xsl:if test="$ead and (count($ead//*[local-name() = 'c']) != count($record//car:component) or count($ead//*[local-name() = 'container']) != count($record//car:container[not(@type='item_barcode')]))">
        <xsl:sequence select="m:issue('output-count', (), '', (), map{})"/>
      </xsl:if>
    </xsl:variable>
    <xsl:variable name="report" as="element(validation-report)">
      <xsl:call-template name="m:make-report">
        <xsl:with-param name="source" select="$source"/>
        <xsl:with-param name="format" select="'yale-custom-csv'"/>
        <xsl:with-param name="diagnostics" select="$evaluation/validation-report/diagnostic, $formal/diagnostic"/><xsl:with-param name="format-checks" select="$evaluation/validation-report/coverage/check[@layer='target'], $formal/check"/>
        <xsl:with-param name="issues" select="$evaluation/validation-report/issue, $projection-issues, $formal/issue"/>
        <xsl:with-param name="canonical-checked" select="exists($record)"/>
        <xsl:with-param name="entry-checked" select="$evaluation/validation-report/@entry-checked = 'true'"/>
        <xsl:with-param name="projection-checked" select="exists($ead)"/>
        <xsl:with-param name="components" select="xs:integer($evaluation/validation-report/@components)"/>
      </xsl:call-template>
    </xsl:variable>
    <xsl:if test="$source != ''">
      <xsl:call-template name="m:save-report">
        <xsl:with-param name="report" select="$report"/>
        <xsl:with-param name="ead-uri" select="string((current-output-uri(), m:artifact-uri($source, '-aspace-ready.xml'))[1])"/>
      </xsl:call-template>
    </xsl:if>
    <xsl:choose>
      <xsl:when test="$report/@errors = '0'">
        <xsl:sequence select="$ead"/>
      </xsl:when>
      <xsl:otherwise>
        <preparation-blocked>
          <message>
            <xsl:value-of select="m:ui('stopped')"/>
          </message>
          <report>
            <xsl:value-of select="m:artifact-uri($source, '-validation.html')"/>
          </report>
        </preparation-blocked>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:template>
</xsl:stylesheet>
