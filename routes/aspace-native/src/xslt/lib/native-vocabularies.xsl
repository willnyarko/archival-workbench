<?xml version="1.0" encoding="UTF-8"?>
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:m="urn:yale:bulk-import-workflow:local"
  exclude-result-prefixes="xs m">
  <!-- Offline Yale TEST snapshot, read from this file whenever a transformation runs. -->
  <xsl:variable name="m:native-vocabularies" select="json-doc(resolve-uri('../../vocabularies/yale-test-native.json', static-base-uri()))"/>
  <xsl:function name="m:native-vocabulary-accepts" as="xs:boolean">
    <xsl:param name="key" as="xs:string"/>
    <xsl:param name="value" as="xs:string"/>
    <xsl:sequence select="$value = $m:native-vocabularies?enumerations($key)?accepted?*"/>
  </xsl:function>
  <xsl:function name="m:native-container-label" as="xs:string">
    <xsl:param name="value" as="xs:string"/>
    <xsl:variable name="entry" select="($m:native-vocabularies?enumerations?container_type?entries?*[?code = $value or ?label = $value])[1]"/>
    <xsl:variable name="labels" select="distinct-values($m:native-vocabularies?enumerations?container_type?entries?*[lower-case(?code) = lower-case($value) or lower-case(?label) = lower-case($value)]?label)"/>
    <!-- Retain the EAD reader's case normalization when the label is unambiguous.
         Do not infer a physical type from unfamiliar text. -->
    <xsl:sequence select="if (exists($entry)) then $entry?label else if (count($labels) = 1) then $labels[1] else if (lower-case($value) = 'oversize') then 'Oversize' else $value"/>
  </xsl:function>
</xsl:stylesheet>
