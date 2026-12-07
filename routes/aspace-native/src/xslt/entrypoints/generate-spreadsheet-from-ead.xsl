<?xml version="1.0" encoding="UTF-8"?>
<!-- Flatten supported EAD to native CSV. target-resource-uri fills the
     Resource URI column when the EAD does not identify the Resource. -->
<xsl:stylesheet version="3.0"
  xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:car="urn:yale:canonical-archival-record:1"
  xmlns:m="urn:yale:bulk-import-workflow:local"
  exclude-result-prefixes="xs car m">

  <xsl:include href="../reader/ead-to-canonical.xsl"/>
  <xsl:include href="../projections/canonical-to-native-importer-csv.xsl"/>

  <xsl:param name="source-name" as="xs:string" select="'ead source'"/>
  <xsl:param name="generated-at" as="xs:string" select="''"/>

  <xsl:template match="/*" priority="-1">
    <xsl:message terminate="yes">This scenario needs an EAD XML document.</xsl:message>
  </xsl:template>

  <xsl:template match="/*[local-name() = 'ead']">
    <xsl:variable name="record" as="element(car:record)">
      <xsl:call-template name="m:ead-to-canonical">
        <xsl:with-param name="ead-root" select="."/>
        <xsl:with-param name="source-name" select="$source-name"/>
        <xsl:with-param name="generated-at" select="$generated-at"/>
      </xsl:call-template>
    </xsl:variable>
    <xsl:call-template name="m:canonical-to-native-importer-csv">
      <xsl:with-param name="record" select="$record"/>
    </xsl:call-template>
  </xsl:template>
</xsl:stylesheet>
