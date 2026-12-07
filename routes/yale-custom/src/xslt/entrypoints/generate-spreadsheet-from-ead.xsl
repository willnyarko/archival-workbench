<?xml version='1.0' encoding='UTF-8'?>
<!-- Flatten EAD independently of import preparation. -->
<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors" xmlns:car="urn:yale:canonical-archival-record:1" xmlns:m="urn:yale:bulk-import-workflow:local" version="3.0" exclude-result-prefixes="xs err car m">
  <xsl:include href="../reader/ead-to-canonical.xsl"/>
  <xsl:include href="../projections/canonical-to-yale-csv.xsl"/>
  <xsl:include href="../lib/validation-core.xsl"/>
  <xsl:include href="../projections/validation-report.xsl"/>
  <xsl:param name="input-uri" as="xs:string" select="''"/>
  <xsl:template match="/*">
    <xsl:variable name="source" select="if (local-name() = 'ead') then string(base-uri(.)) else $input-uri"/>
    <xsl:try>
      <xsl:variable name="ead" select="m:read-xml($source)/*"/>
      <xsl:if test="not(m:is-ead-kind(m:kind-of-root($ead)))">
        <xsl:sequence select="error(QName('urn:yale:bulk-import-workflow:local', 'unsupported-source'))"/>
      </xsl:if>
      <xsl:variable name="record" as="element(car:record)">
        <xsl:call-template name="m:ead-to-canonical">
          <xsl:with-param name="ead-root" select="$ead"/>
        </xsl:call-template>
      </xsl:variable>
      <xsl:if test="count($ead//*[m:ead-is-component(.)]) != count($record//car:component)">
        <xsl:sequence select="error(QName('urn:yale:bulk-import-workflow:local', 'unmapped-components'))"/>
      </xsl:if>
      <xsl:call-template name="m:canonical-to-yale-csv">
        <xsl:with-param name="record" select="$record"/>
        <xsl:with-param name="ead-source" select="$ead" tunnel="yes"/>
      </xsl:call-template>
      <xsl:variable name="report" as="element(validation-report)">
        <xsl:call-template name="m:make-report">
          <xsl:with-param name="source" select="$source"/>
          <xsl:with-param name="format" select="'ead-flattening'"/>
          <xsl:with-param name="issues" select="()"/>
          <xsl:with-param name="entry-checked" select="false()"/>
          <xsl:with-param name="canonical-checked" select="false()"/>
          <xsl:with-param name="projection-checked" select="true()"/>
          <xsl:with-param name="components" select="count($record//car:component)"/>
        </xsl:call-template>
      </xsl:variable>
      <xsl:call-template name="m:save-report">
        <xsl:with-param name="report" select="$report"/>
      </xsl:call-template>
      <xsl:catch>
        <!-- Empty principal output replaces a previous CSV after a failed run. -->
        <xsl:variable name="report" as="element(validation-report)">
          <xsl:call-template name="m:make-report">
            <xsl:with-param name="source" select="$source"/>
            <xsl:with-param name="format" select="'unknown'"/>
            <xsl:with-param name="issues" select="m:failure-issue($err:code)"/>
            <xsl:with-param name="entry-checked" select="false()"/>
            <xsl:with-param name="canonical-checked" select="false()"/>
          </xsl:call-template>
        </xsl:variable>
        <xsl:if test="$source != ''">
          <xsl:call-template name="m:save-report">
            <xsl:with-param name="report" select="$report"/>
          </xsl:call-template>
        </xsl:if>
      </xsl:catch>
    </xsl:try>
  </xsl:template>
</xsl:stylesheet>
