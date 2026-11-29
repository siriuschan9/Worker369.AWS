using namespace System.Management.Automation
using namespace System.Collections.Generic
using namespace Amazon.EC2.Model

function Add-SecurityGroupRule
{
    [CmdletBinding(SupportsShouldProcess)]
    [Alias('sgr_add')]
    param (
        [Parameter(ParameterSetName = 'GroupId', Mandatory, Position = 0, ValueFromPipeline)]
        [ValidatePattern('^sg-([0-9a-fA-F]{8}|[0-9a-fA-F]{17})$')]
        [String]
        $GroupId,

        [Parameter(ParameterSetName = 'GroupName', Mandatory, Position = 0)]
        [string]
        $GroupName,

        [Parameter(ParameterSetName = 'TagName', Mandatory, Position = 0)]
        [string]
        $TagName,

        [Parameter(Mandatory, Position = 1)]
        [ValidatePattern('in|out;.+;.*;.+;.*')] # direction; protocol; port range; remote addresses; description
        [String[]]
        $RuleExpression
    )

    BEGIN
    {
        # IpProtocol = -1 means all protocols
        # FromPort = -1 means all icmp types
        # ToPort   = -1 means all icmp codes
        # For all tcp/udp ports, use 0 to 65535

        # Regular expression for port range
        # Port number is 16 bit
        # Eg. 0 - 65536 => all ports
        $REGEX_PORT_RANGE = '^([0-9]|[1-9][0-9]|[1-9][0-9]{2}|[1-9][0-9]{3}|[1-5][0-9]{4}|6[0-4][0-9]{3}|65[0-4][0-9]{2}|655[0-2][0-9]|6553[0-5])(-([0-9]|[1-9][0-9]|[1-9][0-9]{2}|[1-9][0-9]{3}|[1-5][0-9]{4}|6[0-4][0-9]{3}|65[0-4][0-9]{2}|655[0-2][0-9]|6553[0-5]))?$'

        # Regular expression for ICMP expression: <type>, <code>
        # type and code are both 8-bit numbers
        # Eg. -1, -1 => All ICMP
        # Eg.  8, -1 => echo request
        # Eg.  3,  4 => destinable unreachabled, fragmentation neded but DF was set.
        $REGEX_ICMP_EXPR = '^(([0-9]|[1-9][0-9]|1[0-9][0-9]|2[0-4][0-9]|25[0-5])|\-1),(([0-9]|[1-9][0-9]|1[0-9][0-9]|2[0-4][0-9]|25[0-5])|\-1)$'

        # Regular expression for IPv4 prefix.
        $REGEX_IPV4 = '^(([0-9]|[1-9][0-9]|1[0-9][0-9]|2[0-4][0-9]|25[0-5])\.){3}([0-9]|[1-9][0-9]|1[0-9][0-9]|2[0-4][0-9]|25[0-5])\/([0-9]|[1-2][0-9]|3[0-2])$'

        # Regular expression for IPv6 prefix.
        $REGEX_IPV6 = '^(([]0-9a-fA-F]{0,4}:){1,7}[]0-9a-fA-F]{0,4})\/([0-9]|[1-9][0-9]|1[0-1][0-9]|12[0-8])$'

        # Regular expression for prefix list ID.
        $REGEX_PL = '^pl-([0-9a-fA-F]{8}|[0-9a-fA-F]{17})$'

        # Regular expression for security group ID in local AWS account - Same as $REGEX_SG_ID.
        $REGEX_SG_LOCAL = '^sg-([0-9a-fA-F]{8}|[0-9a-fA-F]{17})$'

        # Regular expression for security group ID in another AWS account.
        $REGEX_SG_FOREIGN = '^\d{12}\/sg-([0-9a-fA-F]{8}|[0-9a-fA-F]{17})$'

        # For easy pick up later.
        $_param_set = $PSCmdlet.ParameterSetName
    }

    PROCESS
    {
        # Copy parameters to private variables
        $_group_id             = $GroupId
        $_group_name           = $GroupName
        $_tag_name             = $TagName
        $_rule_expression_list = $RuleExpression

        $_ingress_list = [List[IpPermission]]::new()
        $_egress_list  = [List[IpPermission]]::new()

        foreach ($_rule_expression in $_rule_expression_list)
        {
            # extract field values from rule expression
            $_fields           = $_rule_expression -split ';'
            $_direction        = $_fields[0].Trim()
            $_protocol         = $_fields[1].Trim()
            $_port_range       = $_fields[2] -replace ' '
            $_remote_addresses = $_fields[3].Trim()
            $_description      = $_fields[4].Trim()

            # Create IpPermissions object
            $_ip_permission                  = [Amazon.EC2.Model.IpPermission]::new()
            $_ip_permission.Ipv4Ranges       = [List[IpRange]]::new()
            $_ip_permission.Ipv6Ranges       = [List[Ipv6Range]]::new()
            $_ip_permission.PrefixListIds    = [List[PrefixListId]]::new()
            $_ip_permission.UserIdGroupPairs = [List[UserIdGroupPair]]::new()
            $_ip_permission.IpProtocol       = $_protocol

            # -1 means all traffic
            if($_protocol -eq -1 -or $_protocol -eq 'all')
            {
                # force -1 on FromPort and ToPort
                $_ip_permission.FromPort = -1
                $_ip_permission.ToPort   = -1
            }
            elseif($_protocol -eq 'icmp' -or $_protocol -eq 'icmpv6')
            {
                $_icmp_expr = $_port_range
                if($_icmp_expr -notmatch $REGEX_ICMP_EXPR)
                {
                    $_error_record = New-ErrorRecord `
                        -ErrorMessage "Invalid ICMP expression: $($_icmp_expr)" `
                        -ErrorId 'InvalidIcmpExpression' `
                        -ErrorCategory InvalidArgument
                    $PSCmdlet.ThrowTerminatingError($_error_record)
                }
                $_icmp_split             = $_icmp_expr -split ','
                $_ip_permission.FromPort = $_icmp_split[0]
                $_ip_permission.ToPort   = $_icmp_split[1]
            }
            elseif($_port_range -eq -1)
            {
                $_ip_permission.FromPort = -1
                $_ip_permission.ToPort   = -1
            }
            else
            {
                if($_port_range -notmatch $REGEX_PORT_RANGE)
                {
                    $_error_record = New-ErrorRecord `
                        -ErrorMessage "Invalid port range: $($_port_range)" `
                        -ErrorId 'InvalidPortRange' `
                        -ErrorCategory InvalidArgument
                    $PSCmdlet.ThrowTerminatingError($_error_record)
                }
                # set ToPort same as FromPort if no range detected
                $_port_split             = $_port_range -split '-'
                $_ip_permission.FromPort = $_port_split[0]
                $_ip_permission.ToPort   = $_port_split[1] ? $_port_split[1] : $_port_split[0]
            }

            # Resolve remote addresses
            $_remote_address_array = $_remote_addresses -split ','
            foreach($_remote_address in $_remote_address_array)
            {
                if($_remote_address -match $REGEX_IPV4)
                {
                    $_ip_permission.Ipv4Ranges.Add([Amazon.EC2.Model.IpRange]@{
                        CidrIp      = $_remote_address
                        Description = $_description
                    })
                }
                elseif($_remote_address -match $REGEX_IPV6)
                {
                    $_ip_permission.Ipv6Ranges.Add([Amazon.EC2.Model.Ipv6Range]@{
                        CidrIpv6    = $_remote_address
                        Description = $_description
                    })
                }
                elseif($_remote_address -match $REGEX_PL)
                {
                    $_ip_permission.PrefixListIds.Add([Amazon.EC2.Model.PrefixListId]@{
                        Id          = $_remote_address
                        Description = $_description
                    })
                }
                elseif($_remote_address -match $REGEX_SG_LOCAL)
                {
                    $_ip_permission.UserIdGroupPairs.Add([Amazon.EC2.Model.UserIdGroupPair]@{
                        GroupId     = $_remote_address
                        Description = $_description
                    })
                }
                elseif($_remote_address -match $REGEX_SG_FOREIGN)
                {
                    $_ip_permission.UserIdGroupPairs.Add([Amazon.EC2.Model.UserIdGroupPair]@{
                        GroupId     = ($_remote_address -split '/')[1]
                        UserId      = ($_remote_address -split '/')[0]
                        Description = $_description
                    })
                }
                else
                {
                    $_error_record = New-ErrorRecord `
                        -ErrorMessage "Invalid remote address: $($_remote_address)" `
                        -ErrorId 'InvalidRemoteAddress' `
                        -ErrorCategory InvalidArgument
                    $PSCmdlet.ThrowTerminatingError($_error_record)
                }
            }
            # We need to clear empty lists, else the API returns error: The request received was invalid.
            if ($_ip_permission.Ipv4Ranges.Count       -eq 0) {$_ip_permission.Ipv4Ranges       = $null}
            if ($_ip_permission.Ipv6Ranges.Count       -eq 0) {$_ip_permission.Ipv6Ranges       = $null}
            if ($_ip_permission.PrefixListIds.Count    -eq 0) {$_ip_permission.PrefixListIds    = $null}
            if ($_ip_permission.UserIdGroupPairs.Count -eq 0) {$_ip_permission.UserIdGroupPairs = $null}

            $_direction -eq 'in' ? $_ingress_list.Add($_ip_permission) : $_egress_list.Add($_ip_permission)
        }

        switch ($_param_set)
        {
            'GroupId' {
                $_filter_name  = 'group-id'
                $_filter_value = $_group_id
            }
            'GroupName' {
                $_filter_name  = 'group-name'
                $_filter_value = $_group_name
            }
            'TagName' {
                $_filter_name  = 'tag:Name'
                $_filter_value = $_tag_name
            }
        }

        try {
            # Try to query the Security Group.
            $_sg_list = Get-EC2SecurityGroup -Verbose:$false -Filter @{
                Name   = $_filter_name
                Values = $_filter_value
            }
        }
        catch {
            # Remove caught exception emitted into $Error list.
            Pop-ErrorRecord $_

            # Report error as non-terminating.
            $PSCmdlet.WriteError($_)

            # Exit early and continue to the next object in the pipeline.
            return
        }

        # If no Security Groups matched the filter value, exit early and move on to the next object
        if (-not $_sg_list)
        {
            Write-Error "No Security Groups were found for '$_filter_value'."
            return
        }

        # If multiple Security Groups matched the filter value, exit early and move on to the next object.
        if ($_sg_list.Count -gt 1)
        {
            Write-Error (
                "Multiple Security Groups were found for '$_filter_value'. " +
                "It must match one Security Group only.")
            return
        }

        # Save a reference to the filtered Security Group.
        $_sg = $_sg_list[0]

        # Generate a friendly string for the Security Group.
        $_format_sg = `
            $_sg | Get-ResourceString -IdPropertyName 'GroupId' -NamePropertyName 'GroupName' -StringFormat IdAndName

        if (-not $PSCmdlet.ShouldProcess($_format_sg, "Add $($_ip_permission_list.Count) security group rule(s)")) {
            return
        }

        # Add security group rule(s).
        try{
            if ($_ingress_list.Count -gt 0) {
                $_added_ingress_list = `
                    Grant-EC2SecurityGroupIngress -Verbose:$false `
                        -GroupId $_sg.GroupId `
                        -IpPermission $_ingress_list.ToArray() |
                    Select-Object -ExpandProperty SecurityGroupRules
            }
            if ($_egress_list.Count -gt 0) {
                $_added_egress_list = `
                    Grant-EC2SecurityGroupEgress -Verbose:$false `
                        -GroupId $_sg.GroupId `
                        -IpPermission $_egress_list.ToArray() |
                    Select-Object -ExpandProperty SecurityGroupRules
            }
            $_added_rule_list = ($_added_ingress_list ?? @()) + ($_added_egress_list ?? @())
            foreach ($_rule in $_added_rule_list) {
                Write-Message -Output "|- $($_rule.SecurityGroupRuleId)"
            }
        }
        catch {
            # Remove caught exception emitted into $Error list.
            Pop-ErrorRecord $_

            # Report error as non-terminating.
            $PSCmdlet.WriteError($_)

            # Exit early and continue to the next object in the pipeline.
            return
        }
    }
}